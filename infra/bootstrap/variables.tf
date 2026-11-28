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

variable "aws_region" {
  description = "Region for the state bucket. Keep it the same as the main stack."
  type        = string
  default     = "ap-south-1"
}
