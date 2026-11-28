output "site_url" {
  description = "Public URL of the site."
  value       = local.use_domain ? "https://${var.domain_name}" : "https://${aws_cloudfront_distribution.site.domain_name}"
}

output "s3_bucket" {
  description = "Set as GitHub repo variable S3_BUCKET."
  value       = aws_s3_bucket.site.bucket
}

output "cloudfront_distribution_id" {
  description = "Set as GitHub repo variable CLOUDFRONT_DISTRIBUTION_ID."
  value       = aws_cloudfront_distribution.site.id
}

output "github_deploy_role_arn" {
  description = "Set as GitHub repo variable AWS_ROLE_ARN."
  value       = aws_iam_role.github_deploy.arn
}

output "aws_region" {
  description = "Set as GitHub repo variable AWS_REGION."
  value       = var.aws_region
}
