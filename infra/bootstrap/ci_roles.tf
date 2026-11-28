# IAM roles for the Terraform pipeline (.github/workflows/terraform.yml).
#
# They live in this bootstrap stack, which is only applied by a human with admin rights,
# so the pipeline can never change its own permissions.
#
#   tf-plan  : read-only. Used by pull requests and by the plan step on main.
#   tf-apply : can change this project's resources. Only usable from the "production"
#              GitHub Environment, which requires a manual approval before the job starts.

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com" # created by the main stack
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  p          = var.project_name

  # Resources the main stack manages all share the project prefix.
  scoped = {
    buckets    = ["arn:aws:s3:::${local.p}-*", "arn:aws:s3:::${local.p}-*/*"]
    lambda     = "arn:aws:lambda:*:${local.account_id}:function:${local.p}-*"
    dynamodb   = "arn:aws:dynamodb:*:${local.account_id}:table/${local.p}-*"
    log_groups = "arn:aws:logs:*:${local.account_id}:log-group:/aws/lambda/${local.p}-*"
    roles      = "arn:aws:iam::${local.account_id}:role/${local.p}-*"
    ci_roles   = "arn:aws:iam::${local.account_id}:role/${local.p}-tf-*"
    budgets    = "arn:aws:budgets::${local.account_id}:budget/${local.p}-*"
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

# ---------- plan role: read-only ----------

data "aws_iam_policy_document" "plan" {
  statement {
    sid       = "ReadProjectBucketsAndState"
    actions   = ["s3:Get*", "s3:List*"]
    resources = local.scoped.buckets
  }
  statement {
    sid = "ReadOnlyDescribe"
    actions = [
      "cloudfront:Get*", "cloudfront:List*", "cloudfront:Describe*",
      "apigateway:GET",
      "lambda:Get*", "lambda:List*",
      "dynamodb:Describe*", "dynamodb:List*",
      "iam:Get*", "iam:List*",
      "logs:Describe*", "logs:List*",
      "budgets:ViewBudget", "budgets:ListTagsForResource",
      "acm:Describe*", "acm:List*", "acm:Get*",
      "route53:Get*", "route53:List*",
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

# ---------- apply role: scoped write ----------
# Note: any role that can create IAM roles and Lambda functions is powerful. The real
# safeguards are the approval gate, the reviewed plan, and the explicit denies below.

data "aws_iam_policy_document" "apply" {
  statement {
    sid       = "ProjectBuckets"
    actions   = ["s3:*"]
    resources = local.scoped.buckets
  }
  statement {
    sid       = "ProjectLambda"
    actions   = ["lambda:*"]
    resources = [local.scoped.lambda]
  }
  statement {
    sid       = "ProjectDynamoDB"
    actions   = ["dynamodb:*"]
    resources = [local.scoped.dynamodb]
  }
  statement {
    sid       = "ProjectLogGroups"
    actions   = ["logs:*"]
    resources = [local.scoped.log_groups, "${local.scoped.log_groups}:*"]
  }
  statement {
    sid       = "ProjectBudgets"
    actions   = ["budgets:*"]
    resources = [local.scoped.budgets]
  }
  statement {
    sid = "ServicesWithoutNameScoping"
    actions = [
      "cloudfront:*",
      "apigateway:*",
      "acm:*",
      "route53:*",
      "logs:DescribeLogGroups",
      "lambda:ListFunctions",
      "lambda:GetAccountSettings",
      "dynamodb:ListTables",
    ]
    resources = ["*"]
  }
  statement {
    sid = "ProjectRoles"
    actions = [
      "iam:Get*", "iam:List*",
      "iam:CreateRole", "iam:DeleteRole", "iam:UpdateRole", "iam:UpdateAssumeRolePolicy",
      "iam:TagRole", "iam:UntagRole",
      "iam:PutRolePolicy", "iam:DeleteRolePolicy",
    ]
    resources = [local.scoped.roles]
  }
  statement {
    sid       = "PassLambdaRole"
    actions   = ["iam:PassRole"]
    resources = [local.scoped.roles]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["lambda.amazonaws.com"]
    }
  }
  statement {
    sid = "GitHubOIDCProvider"
    actions = [
      "iam:GetOpenIDConnectProvider", "iam:ListOpenIDConnectProviders",
      "iam:CreateOpenIDConnectProvider", "iam:DeleteOpenIDConnectProvider",
      "iam:UpdateOpenIDConnectProviderThumbprint",
      "iam:AddClientIDToOpenIDConnectProvider", "iam:RemoveClientIDFromOpenIDConnectProvider",
      "iam:TagOpenIDConnectProvider", "iam:UntagOpenIDConnectProvider",
    ]
    resources = ["arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"]
  }

  # --- guardrails ---
  statement {
    sid       = "NeverTouchCIRoles"
    effect    = "Deny"
    actions   = ["iam:*"]
    resources = [local.scoped.ci_roles]
  }
  statement {
    sid    = "NoManagedPolicyAttachments" # the stack only uses inline policies
    effect = "Deny"
    actions = [
      "iam:AttachRolePolicy", "iam:DetachRolePolicy", "iam:PutRolePermissionsBoundary",
      "iam:CreatePolicy", "iam:CreatePolicyVersion",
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
