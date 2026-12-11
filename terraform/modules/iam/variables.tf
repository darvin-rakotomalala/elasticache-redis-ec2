###########################################
## IAM VARIABLES
###########################################

variable "github_org" {
  description = "GitHub organization"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository"
  type        = string
}

variable "current_account_id" {
  description = "Current account ID"
  type        = string
}

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "ssm_redis_endpoint_parameter_arn" {
  description = "ARN of the SSM parameter holding the Redis configuration endpoint. Use it to scope ssm:GetParameter in IAM policies."
  type        = string
}

variable "ssm_redis_port_parameter_arn" {
  description = "ARN of the SSM parameter holding the Redis port."
  type        = string
}

variable "ssm_db_writer_endpoint_parameter_arn" {
  description = "ARN of the SSM parameter holding the Aurora writer endpoint."
  type        = string
}

variable "ssm_db_reader_endpoint_parameter_arn" {
  description = "ARN of the SSM parameter holding the Aurora reader endpoint."
  type        = string
}

variable "db_credentials_secret_arn" {
  description = "ARN of the Secrets Manager secret holding the RDS master credentials"
  type        = string
}

variable "redis_auth_token_secret_arn" {
  description = "ARN of the Secrets Manager secret storing the Redis AUTH token"
  type        = string
}

variable "kms_key_arn" {
  description = "ARN of the customer-managed KMS key. Use this for kms_key_id / kms_key_arn arguments on dependent resources."
  type        = string
}

variable "primary_region" {
  description = "Primary region"
  type        = string
}

variable "jar_artifacts_bucket_arn" {
  description = "ARN of the S3 bucket storing the Spring Boot JAR artifact"
  type        = string
}

variable "log_group_app_arn" {
  description = "ARN of the application CloudWatch log group. Use it to scope logs:PutLogEvents in the instance role."
  type        = string
}

variable "current_partition" {
  description = "Current partition account ID"
  type        = string
  # default = data.aws_partition.current.partition
}
