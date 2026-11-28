variable "project_name" {
  description = "Prefix for the state bucket name."
  type        = string
  default     = "portfolio"
}

variable "aws_region" {
  description = "Region for the state bucket. Keep it the same as the main stack."
  type        = string
  default     = "ap-south-1"
}
