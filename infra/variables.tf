variable "project_name" {
  description = "Prefix used for resource names."
  type        = string
  default     = "portfolio"
}

variable "aws_region" {
  description = "Region for S3, Lambda, API Gateway and DynamoDB."
  type        = string
  default     = "ap-south-1"
}

variable "github_repo" {
  description = "GitHub repository allowed to deploy, as owner/name."
  type        = string
  default     = "manish-0911/portfolio"
}

variable "github_oidc_sub_prefix" {
  description = <<-EOT
    Subject-claim prefix GitHub puts in OIDC tokens for this repo. Repos with immutable subject claims
    use owner and repo IDs instead of names, which a renamed or re-created repo can't impersonate.
    Find yours with: gh api repos/OWNER/REPO/actions/oidc/customization/sub --jq .sub_claim_prefix
    Set to "" to fall back to the classic name-based form: repo:OWNER/REPO
  EOT
  type        = string
  default     = "repo:manish-0911@141442577/portfolio@1475575980"
}

variable "github_branch" {
  description = "Only workflows running on this branch can assume the deploy role."
  type        = string
  default     = "main"
}

variable "create_github_oidc_provider" {
  description = "Set to false if the GitHub OIDC provider already exists in this AWS account."
  type        = bool
  default     = true
}

variable "domain_name" {
  description = "Hostname the site is served on. Leave empty to use only the CloudFront URL."
  type        = string
  default     = "portfolio.manish.devops.living"
}

variable "redirect_domains" {
  description = <<-EOT
    Extra hostnames that 301-redirect to domain_name (path and query string kept), so the site
    and its analytics live on one canonical address. Each must be covered by the certificate,
    and with external DNS each needs a CNAME to `cloudfront_domain` (see the `dns_records` output).
  EOT
  type        = list(string)
  default     = ["manish.devops.living"]

  validation {
    condition     = !contains(var.redirect_domains, var.domain_name)
    error_message = "redirect_domains must not include domain_name itself, or it would redirect to itself."
  }
}

variable "certificate_domain" {
  description = "Primary name on the ACM certificate. Empty means domain_name."
  type        = string
  default     = "devops.living"
}

variable "certificate_sans" {
  description = <<-EOT
    Extra names on the certificate. A wildcard matches exactly one label, so *.devops.living
    covers portfolio.devops.living but NOT portfolio.manish.devops.living; that needs *.manish.devops.living.
  EOT
  type        = list(string)
  default     = ["*.devops.living", "*.manish.devops.living"]
}

variable "route53_zone_name" {
  description = "Route 53 hosted zone for domain_name. Leave empty when DNS is hosted elsewhere (see domain.tf)."
  type        = string
  default     = ""
}

variable "certificate_validated" {
  description = <<-EOT
    External DNS only. Keep false until the validation CNAMEs are in place and ACM shows the
    certificate as Issued, then set true to attach it (and the alias) to CloudFront.
  EOT
  type        = bool
  default     = true
}

variable "budget_alert_email" {
  description = "Email for AWS Budgets alerts. Leave empty to skip creating the budget."
  type        = string
  default     = ""
}

variable "monthly_budget_usd" {
  description = "Monthly cost threshold for the budget alert."
  type        = string
  default     = "2"
}
