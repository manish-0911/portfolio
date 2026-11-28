output "state_bucket" {
  description = "Name of the Terraform state bucket."
  value       = aws_s3_bucket.state.bucket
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
