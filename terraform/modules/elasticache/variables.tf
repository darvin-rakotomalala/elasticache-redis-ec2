###########################################
## ELASTICACHE REDIS VARIABLES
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

variable "kms_key_arn" {
  description = "ARN of the customer-managed KMS key. Use this for kms_key_id / kms_key_arn arguments on dependent resources."
  type        = string
}

variable "engine_version" {
  description = "ElastiCache for Redis engine version."
  type        = string
}

variable "node_type" {
  description = "Cache node type (current-generation Graviton; cache.r7g.large in prod)."
  type        = string
}

variable "num_node_groups" {
  description = "Number of Redis shards."
  type        = number
}

variable "replicas_per_node_group" {
  description = "Replicas per shard. Must be >= 1 for Multi-AZ."
  type        = number

  validation {
    condition     = var.replicas_per_node_group >= 1 && var.replicas_per_node_group <= 5
    error_message = "replicas_per_node_group must be between 1 and 5."
  }
}

variable "redis_snapshot_retention_days" {
  description = "Redis automatic backup retention in days."
  type        = number
}

variable "elasticache_subnet_group_name" {
  description = "Name of the ElastiCache subnet group."
  type        = string
}

variable "redis_security_group_id" {
  description = "ID of the ElastiCache for Redis security group."
  type        = string
}

variable "apply_immediately" {
  description = "Apply ElastiCache / Aurora modifications immediately instead of in the next maintenance window. Keep false in prod."
  type        = bool
}

variable "log_group_slow_name" {
  description = "Name of the Redis slow log CloudWatch log group."
  type        = string
}

variable "log_group_engine_name" {
  description = "Name of the Redis engine log CloudWatch log group."
  type        = string
}
