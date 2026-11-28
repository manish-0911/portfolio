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
  description = "Optional custom domain, e.g. manishkumar.dev. Leave empty to use the CloudFront URL."
  type        = string
  default     = ""
}

variable "route53_zone_name" {
  description = "Route 53 hosted zone that holds domain_name, e.g. manishkumar.dev. Required when domain_name is set."
  type        = string
  default     = ""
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
