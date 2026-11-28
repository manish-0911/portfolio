output "state_bucket" {
  description = "Name of the Terraform state bucket."
  value       = aws_s3_bucket.state.bucket
}

output "permissions_boundary_arn" {
  description = "Boundary the main stack attaches to every role it creates."
  value       = aws_iam_policy.boundary.arn
}

output "tf_plan_role_arn" {
  description = "Set as GitHub repo variable TF_PLAN_ROLE_ARN."
  value       = aws_iam_role.tf_plan.arn
}

output "tf_apply_role_arn" {
  description = "Set as GitHub repo variable TF_APPLY_ROLE_ARN."
  value       = aws_iam_role.tf_apply.arn
}

# Write this to ../backend.hcl (git-ignored) so the account ID stays out of the public repo:
#   terraform output -raw backend_config > ../backend.hcl
output "backend_config" {
  description = "Partial backend configuration for the main stack."
  value       = <<-EOT
    bucket = "${aws_s3_bucket.state.bucket}"
    region = "${var.aws_region}"
  EOT
}
