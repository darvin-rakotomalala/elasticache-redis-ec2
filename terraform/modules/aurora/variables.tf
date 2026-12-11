###########################################
## AURORA VARIABLES
###########################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "data_azs_name" {
  description = "List of availability zone names to deploy subnets into."
  type        = list(string)
}

variable "aurora_engine_version" {
  description = "Aurora PostgreSQL version. Pin a release that is in standard support (check: aws rds describe-db-engine-versions --engine aurora-postgresql --default-only). A major-only value (e.g. 17) lets Aurora choose its default minor."
  type        = string
}

variable "aurora_instance_class" {
  description = "Aurora instance class."
  type        = string
}

variable "aurora_reader_count" {
  description = "Number of Terraform-managed Aurora readers (one writer is always created)."
  type        = number
}

variable "database_name" {
  description = "Initial database name."
  type        = string
}

variable "kms_key_arn" {
  description = "ARN of the customer-managed KMS key. Use this for kms_key_id / kms_key_arn arguments on dependent resources."
  type        = string
}

variable "master_username" {
  description = "Master username for the Aurora cluster"
  type        = string
}

variable "random_password_db_master_result" {
  description = "Random password db master result"
  type        = string
  sensitive   = true
}

variable "apply_immediately" {
  description = "Apply ElastiCache / Aurora modifications immediately instead of in the next maintenance window. Keep false in prod."
  type        = bool
}

variable "log_group_aurora_postgresql" {
  description = "Name of the CloudWatch Logs log group that receives the Aurora PostgreSQL logs."
  type        = string
}

variable "db_subnet_group_name" {
  description = "Name of the Aurora/RDS DB subnet group."
  type        = string
}

variable "aurora_security_group_id" {
  description = "ID of the Aurora PostgreSQL security group."
  type        = string
}
