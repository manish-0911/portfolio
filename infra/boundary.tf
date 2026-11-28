# The permissions boundary is created by ./bootstrap (so the pipeline can't edit it).
# Every role in this stack must attach it, or the apply role isn't allowed to create or change the role.

data "aws_caller_identity" "current" {}

locals {
  permissions_boundary_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/${var.project_name}-boundary"
}
