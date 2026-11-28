variable "project_name" {
  description = "Prefix for the state bucket name."
  type        = string
  default     = "portfolio"
}

variable "github_oidc_sub_prefix" {
  description = "OIDC subject prefix for the repo (immutable form). Must match the main stack's value."
  type        = string
  default     = "repo:manish-0911@141442577/portfolio@1475575980"
}

variable "github_branch" {
  description = "Branch whose pushes may run terraform plan."
  type        = string
  default     = "main"
}

variable "apply_environment" {
  description = "GitHub Environment (with required reviewers) allowed to run terraform apply."
  type        = string
  default     = "production"
}

variable "route53_zone_id" {
  description = <<-EOT
    Hosted zone ID of the site's custom domain. Leave empty while there's no custom domain:
    the apply role then gets no Route 53 or ACM write access at all.
  EOT
  type        = string
  default     = ""
}

variable "manage_certificate" {
  description = "Let the apply role request and manage ACM certificates in us-east-1 without a Route 53 zone (DNS hosted elsewhere)."
  type        = bool
  default     = true
}

variable "aws_region" {
  description = "Region for the state bucket. Keep it the same as the main stack."
  type        = string
  default     = "ap-south-1"
}
