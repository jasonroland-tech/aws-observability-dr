variable "region" {
  type    = string
  default = "us-east-2"
}

variable "dr_region" {
  type    = string
  default = "us-west-2"
}

variable "name" {
  description = "Prefix used by aws-app-platform."
  type        = string
  default     = "lakeview-dev"
}

variable "alert_email" {
  description = "Who gets paged. Set in terraform.tfvars."
  type        = string
}

variable "monthly_budget_usd" {
  description = "Monthly spend limit for the dev account before someone gets emailed."
  type        = number
  default     = 30
}
