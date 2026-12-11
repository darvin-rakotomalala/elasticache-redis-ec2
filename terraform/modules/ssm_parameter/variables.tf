###########################################
## SSM PARAMETER STORE VARIABLES
###########################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "data_local_ssm_prefix" {
  description = "SSM Parameter Store path prefix under which the local data tier's connection parameters (e.g. Redis and Aurora endpoints) are stored."
  type        = string
}

variable "redis_configuration_endpoint_address" {
  description = "Configuration endpoint address for cluster-mode-enabled Redis"
  type        = string
}

variable "redis_port" {
  description = "Port on which the Redis cluster accepts connections"
  type        = string
}

variable "aurora_writer_endpoint" {
  description = "Cluster (writer) endpoint. Always points to the current writer instance, including after a failover."
  type        = string
}

variable "aurora_reader_endpoint" {
  description = "Reader endpoint. Load-balances read connections across the reader instances."
  type        = string
}

variable "kms_key_id" {
  description = "ID of the customer-managed KMS key. Use this for kms_key_id / kms_key_arn arguments on dependent resources."
  type        = string
}
