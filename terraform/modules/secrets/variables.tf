############################################
# SECRETS MANAGER VARIABLES
############################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "kms_key_arn" {
  description = "ARN of the KMS key used for Secrets Manager encryption"
  type        = string
}

variable "db_name" {
  description = "Initial PostgreSQL database name"
  type        = string
}

variable "master_username" {
  description = "Master username for the RDS PostgreSQL instance"
  type        = string
}

variable "aurora_port" {
  description = "Port the Aurora PostgreSQL instance listens on"
  type        = string
}

variable "aurora_endpoint" {
  description = "Hostname of the Aurora PostgreSQL primary instance"
  type        = string
}
