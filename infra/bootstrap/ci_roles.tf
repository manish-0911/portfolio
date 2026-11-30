# IAM roles for the Terraform pipeline (.github/workflows/terraform.yml).
#
# They live in this bootstrap stack, which is only applied by a human with admin rights,
# so the pipeline can never change its own permissions.
#
#   tf-plan  : read-only, scoped to this project's resources. Used by PRs and the plan step on main.
#   tf-apply : can change this project's resources. Only usable from the "production"
#              GitHub Environment, which requires a manual approval before the job starts.
#              Every role it creates or edits must carry the permissions boundary (boundary.tf).

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com" # created by the main stack
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  p          = var.project_name
  use_domain = var.route53_zone_id != ""
  use_acm    = local.use_domain || var.manage_certificate

  arn = {
    buckets       = ["arn:aws:s3:::${local.p}-*"] # the trailing * also matches objects (bucket/key)
    lambda        = "arn:aws:lambda:*:${local.account_id}:function:${local.p}-*"
    dynamodb      = "arn:aws:dynamodb:*:${local.account_id}:table/${local.p}-*"
    log_groups    = "arn:aws:logs:*:${local.account_id}:log-group:/aws/lambda/${local.p}-*"
    roles         = "arn:aws:iam::${local.account_id}:role/${local.p}-*"
    ci_roles      = "arn:aws:iam::${local.account_id}:role/${local.p}-tf-*"
    oidc_provider = "arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"
    budgets       = "arn:aws:budgets::${local.account_id}:budget/${local.p}-*"
    # HTTP APIs (API Gateway v2) in this region only: excludes REST APIs, custom domains,
    # usage plans, API keys and account-level settings.
    http_apis = [
      "arn:aws:apigateway:${var.aws_region}::/apis",
      "arn:aws:apigateway:${var.aws_region}::/apis/*",
      "arn:aws:apigateway:${var.aws_region}::/tags/*",
    ]
    distributions = "arn:aws:cloudfront::${local.account_id}:distribution/*"
    oacs          = "arn:aws:cloudfront::${local.account_id}:origin-access-control/*"
    functions     = "arn:aws:cloudfront::${local.account_id}:function/${local.p}-*"
    certificates  = "arn:aws:acm:us-east-1:${local.account_id}:certificate/*"
  }
}

# ---------- trust policies ----------

data "aws_iam_policy_document" "plan_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "${var.github_oidc_sub_prefix}:pull_request",
        "${var.github_oidc_sub_prefix}:ref:refs/heads/${var.github_branch}",
      ]
    }
  }
}

data "aws_iam_policy_document" "apply_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    # Jobs that use a GitHub Environment get an environment-based subject, so only the
    # approval-gated "production" environment can assume this role.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${var.github_oidc_sub_prefix}:environment:${var.apply_environment}"]
    }
  }
}

# ---------- plan role: read-only, project-scoped ----------

data "aws_iam_policy_document" "plan" {
  statement {
    sid       = "ProjectBucketsAndState"
    actions   = ["s3:Get*", "s3:List*"]
    resources = local.arn.buckets
  }
  statement {
    sid       = "ProjectLambda"
    actions   = ["lambda:Get*", "lambda:List*"]
    resources = [local.arn.lambda]
  }
  statement {
    sid       = "ProjectTables"
    actions   = ["dynamodb:Describe*", "dynamodb:ListTagsOfResource"]
    resources = [local.arn.dynamodb]
  }
  statement {
    sid       = "ProjectLogGroups"
    actions   = ["logs:ListTagsForResource", "logs:ListTagsLogGroup"]
    resources = [local.arn.log_groups] # the trailing * also matches log streams
  }
  statement {
    sid       = "ProjectIAM"
    actions   = ["iam:Get*", "iam:List*"]
    resources = [local.arn.roles, local.arn.oidc_provider, local.boundary_arn]
  }
  statement {
    sid       = "ProjectBudgets"
    actions   = ["budgets:ViewBudget", "budgets:ListTagsForResource"]
    resources = [local.arn.budgets]
  }
  statement {
    sid       = "ProjectHttpApis"
    actions   = ["apigateway:GET"]
    resources = local.arn.http_apis
  }
  statement {
    sid       = "ProjectCloudFrontFunctions"
    actions   = ["cloudfront:DescribeFunction", "cloudfront:GetFunction"]
    resources = [local.arn.functions]
  }
  # These reads can't be narrowed by name. They return configuration, not data or code.
  statement {
    sid = "UnscopedConfigReads"
    actions = [
      "logs:DescribeLogGroups",
      "cloudfront:Get*", "cloudfront:List*",
      "acm:DescribeCertificate", "acm:ListCertificates", "acm:ListTagsForCertificate",
      "route53:GetHostedZone", "route53:ListHostedZones*", "route53:ListResourceRecordSets",
      "route53:GetChange", "route53:ListTagsForResource",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role" "tf_plan" {
  name                 = "${local.p}-tf-plan"
  assume_role_policy   = data.aws_iam_policy_document.plan_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "tf_plan" {
  name   = "read-only"
  role   = aws_iam_role.tf_plan.id
  policy = data.aws_iam_policy_document.plan.json
}

# ---------- apply role: scoped write, escalation-proof IAM ----------

data "aws_iam_policy_document" "apply" {
  # --- project resources, scoped by name ---
  statement {
    sid       = "ProjectBuckets"
    actions   = ["s3:*"]
    resources = local.arn.buckets
  }
  statement {
    sid       = "ProjectLambda"
    actions   = ["lambda:*"]
    resources = [local.arn.lambda]
  }
  statement {
    sid       = "ProjectDynamoDB"
    actions   = ["dynamodb:*"]
    resources = [local.arn.dynamodb]
  }
  statement {
    sid       = "ProjectLogGroups"
    actions   = ["logs:*"]
    resources = [local.arn.log_groups] # the trailing * also matches log streams
  }
  statement {
    sid       = "ProjectBudgets"
    actions   = ["budgets:*"]
    resources = [local.arn.budgets]
  }
  statement {
    sid       = "ProjectHttpApis"
    actions   = ["apigateway:GET", "apigateway:POST", "apigateway:PUT", "apigateway:PATCH", "apigateway:DELETE"] # tagging = these verbs on /tags/*
    resources = local.arn.http_apis
  }

  # --- CloudFront: distributions, OAC and this project's functions (no key groups, KeyValueStore, etc.) ---
  statement {
    sid       = "CloudFrontDistributionsAndOAC"
    actions   = ["cloudfront:*Distribution*", "cloudfront:*OriginAccessControl*", "cloudfront:TagResource", "cloudfront:UntagResource", "cloudfront:ListTagsForResource"]
    resources = [local.arn.distributions, local.arn.oacs]
  }
  statement {
    sid = "ProjectCloudFrontFunctions" # Create/Update/Publish/Describe/Get/Test/DeleteFunction
    # Tagging too: CreateFunction with the provider's default_tags needs TagResource on the function.
    actions   = ["cloudfront:*Function", "cloudfront:TagResource", "cloudfront:UntagResource", "cloudfront:ListTagsForResource"]
    resources = [local.arn.functions]
  }
  statement {
    sid       = "UnscopedListsAndDescribes"
    actions   = ["cloudfront:ListDistributions", "cloudfront:ListOriginAccessControls", "logs:DescribeLogGroups", "lambda:ListFunctions", "lambda:GetAccountSettings", "dynamodb:ListTables"]
    resources = ["*"]
  }

  # --- IAM: every created/edited role must carry the permissions boundary ---
  statement {
    sid       = "ReadProjectIAM"
    actions   = ["iam:Get*", "iam:List*"]
    resources = [local.arn.roles, local.arn.oidc_provider, local.boundary_arn]
  }
  statement {
    sid       = "ChangeRolesOnlyWithBoundary"
    actions   = ["iam:CreateRole", "iam:PutRolePolicy", "iam:DeleteRolePolicy", "iam:PutRolePermissionsBoundary"]
    resources = [local.arn.roles]
    condition {
      test     = "StringEquals"
      variable = "iam:PermissionsBoundary"
      values   = [local.boundary_arn]
    }
  }
  statement {
    sid       = "ManageRoleMetadata" # can't add permissions; the boundary still caps the role
    actions   = ["iam:DeleteRole", "iam:UpdateRole", "iam:UpdateAssumeRolePolicy", "iam:TagRole", "iam:UntagRole"]
    resources = [local.arn.roles]
  }
  statement {
    sid       = "PassRolesToLambdaOnly"
    actions   = ["iam:PassRole"]
    resources = [local.arn.roles]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["lambda.amazonaws.com"]
    }
  }
  statement {
    sid = "GitHubOIDCProvider"
    actions = [
      "iam:CreateOpenIDConnectProvider", "iam:DeleteOpenIDConnectProvider",
      "iam:UpdateOpenIDConnectProviderThumbprint",
      "iam:AddClientIDToOpenIDConnectProvider", "iam:RemoveClientIDFromOpenIDConnectProvider",
      "iam:TagOpenIDConnectProvider", "iam:UntagOpenIDConnectProvider",
    ]
    resources = [local.arn.oidc_provider]
  }

  # --- custom domain: no access at all unless a hosted zone is configured ---
  dynamic "statement" {
    for_each = local.use_domain ? [1] : []
    content {
      sid       = "OwnHostedZoneRecords"
      actions   = ["route53:ChangeResourceRecordSets", "route53:ListResourceRecordSets", "route53:GetHostedZone"]
      resources = ["arn:aws:route53:::hostedzone/${var.route53_zone_id}"]
    }
  }
  dynamic "statement" {
    for_each = local.use_domain ? [1] : []
    content {
      sid       = "DomainLookups"
      actions   = ["route53:GetChange", "route53:ListHostedZones*"]
      resources = ["*"]
    }
  }
  # --- ACM certificate: also needed when DNS is hosted outside Route 53 ---
  dynamic "statement" {
    for_each = local.use_acm ? [1] : []
    content {
      sid       = "RequestCertificates" # can't be scoped: the ARN doesn't exist until the request
      actions   = ["acm:RequestCertificate", "acm:ListCertificates"]
      resources = ["*"]
      condition {
        test     = "StringEquals"
        variable = "aws:RequestedRegion"
        values   = ["us-east-1"] # the only region CloudFront takes certificates from
      }
    }
  }
  dynamic "statement" {
    for_each = local.use_acm ? [1] : []
    content {
      sid       = "OwnCertificates"
      actions   = ["acm:DescribeCertificate", "acm:DeleteCertificate", "acm:AddTagsToCertificate", "acm:RemoveTagsFromCertificate", "acm:ListTagsForCertificate"]
      resources = [local.arn.certificates]
    }
  }

  # --- guardrails (explicit denies always win) ---
  statement {
    sid       = "NeverTouchCIRoles"
    effect    = "Deny"
    actions   = ["iam:*"]
    resources = [local.arn.ci_roles]
  }
  statement {
    sid       = "NeverRemoveBoundary"
    effect    = "Deny"
    actions   = ["iam:DeleteRolePermissionsBoundary"]
    resources = ["*"]
  }
  statement {
    sid    = "NoManagedPoliciesOrBoundaryEdits" # the stack only uses inline policies
    effect = "Deny"
    actions = [
      "iam:AttachRolePolicy", "iam:DetachRolePolicy",
      "iam:CreatePolicy", "iam:CreatePolicyVersion", "iam:DeletePolicy",
      "iam:DeletePolicyVersion", "iam:SetDefaultPolicyVersion",
    ]
    resources = ["*"]
  }
  statement {
    sid         = "StateBucketObjectsOnly"
    effect      = "Deny"
    not_actions = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket", "s3:GetBucketLocation"]
    resources   = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
  }
}

resource "aws_iam_role" "tf_apply" {
  name                 = "${local.p}-tf-apply"
  assume_role_policy   = data.aws_iam_policy_document.apply_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "tf_apply" {
  name   = "scoped-apply"
  role   = aws_iam_role.tf_apply.id
  policy = data.aws_iam_policy_document.apply.json
}
