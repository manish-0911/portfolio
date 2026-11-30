output "site_url" {
  description = "Public URL of the site."
  value       = local.attach_cert ? "https://${var.domain_name}" : "https://${aws_cloudfront_distribution.site.domain_name}"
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

output "cloudfront_domain" {
  description = "CNAME target for domain_name and redirect_domains at your DNS provider (external DNS only)."
  value       = aws_cloudfront_distribution.site.domain_name
}

output "dns_records" {
  description = "CNAMEs to create at your DNS provider (external DNS only): every served hostname -> CloudFront."
  value = local.use_domain && !local.use_route53 ? [
    for d in local.served_domains : { name = d, type = "CNAME", value = aws_cloudfront_distribution.site.domain_name }
  ] : []
}

output "acm_certificate_status" {
  description = "PENDING_VALIDATION until the validation CNAMEs resolve, then ISSUED."
  value       = local.use_domain ? aws_acm_certificate.site[0].status : null
}

output "acm_validation_records" {
  description = "CNAMEs to add at your DNS provider to validate the certificate (external DNS only)."
  value = local.use_domain && !local.use_route53 ? distinct([
    for dvo in aws_acm_certificate.site[0].domain_validation_options : {
      name  = dvo.resource_record_name
      type  = dvo.resource_record_type
      value = dvo.resource_record_value
    }
  ]) : []
}
