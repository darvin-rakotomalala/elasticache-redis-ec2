###########################################
## KMS VARIABLES
###########################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "primary_region" {
  description = "Primary region"
  type        = string
}

variable "current_account_id" {
  description = "Current account ID"
  type        = string
}

variable "log_group_slow_arn" {
  description = "ARN of the Redis slow log CloudWatch log group."
  type        = string
}

variable "log_group_engine_arn" {
  description = "ARN of the Redis engine log CloudWatch log group."
  type        = string
}
