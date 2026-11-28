# Permissions boundary for every role the main stack creates (Lambda role, site deploy role).
#
# A boundary is a ceiling: a role's effective permissions are the overlap of its own policies
# and this boundary. The apply role can only create or edit roles that carry this boundary
# (see ci_roles.tf), so even a malicious inline policy can never grant more than what's below.

locals {
  boundary_name = "${var.project_name}-boundary"
  boundary_arn  = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/${local.boundary_name}"
}

data "aws_iam_policy_document" "boundary" {
  statement {
    sid       = "VisitCounterTable"
    actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem", "dynamodb:PutItem"]
    resources = ["arn:aws:dynamodb:*:${local.account_id}:table/${var.project_name}-*"]
  }

  statement {
    sid       = "LambdaLogs"
    actions   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["arn:aws:logs:*:${local.account_id}:log-group:/aws/lambda/${var.project_name}-*"]
  }

  statement {
    sid       = "Tracing" # X-Ray has no resource-level permissions
    actions   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"]
    resources = ["*"]
  }

  # Site buckets only. The Terraform state bucket (portfolio-tfstate-*) is deliberately excluded.
  statement {
    sid       = "SiteBucketList"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${var.project_name}-site-*"]
  }
  statement {
    sid       = "SiteBucketObjects"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::${var.project_name}-site-*/*"]
  }

  statement {
    sid       = "CacheInvalidation"
    actions   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]
    resources = ["arn:aws:cloudfront::${local.account_id}:distribution/*"]
  }
}

resource "aws_iam_policy" "boundary" {
  name        = local.boundary_name
  description = "Permissions boundary (maximum permissions) for roles created by the ${var.project_name} stack"
  policy      = data.aws_iam_policy_document.boundary.json
}
