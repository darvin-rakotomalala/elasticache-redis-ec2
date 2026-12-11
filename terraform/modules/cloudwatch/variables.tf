###########################################
## CLOUDWATCH VARIABLES
###########################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {
  description = "Map of tags applied to all resources that support tagging."
}

variable "log_retention_days" {
  description = "Retention of every CloudWatch log group. Use 365 where a scanner (CKV_AWS_338) or compliance requires it."
  type        = number
}

variable "kms_key_arn" {
  description = "ARN of the customer-managed KMS key. Use this for kms_key_id / kms_key_arn arguments on dependent resources."
  type        = string
}

variable "data_local_log_group_slow" {
  description = "Name of the CloudWatch log group that receives the Redis (ElastiCache) slow log."
  type        = string
}

variable "data_local_log_group_engine" {
  description = "Name of the CloudWatch log group that receives the Redis (ElastiCache) engine log."
  type        = string
}

variable "data_local_log_group_app" {
  description = "Name of the CloudWatch log group that receives the application (EC2) logs."
  type        = string
}

variable "data_local_log_group_flow" {
  description = "Name of the CloudWatch log group that receives the VPC flow logs."
  type        = string
}

variable "data_local_log_group_aurora" {
  description = "Name of the CloudWatch log group that receives the Aurora PostgreSQL logs."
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

variable "aurora_instance_ids_planned" {
  description = "Aurora instance identifiers, writer first and then the readers (for example <prefix>-aurora-1, <prefix>-aurora-2)."
  type        = list(string)
}

variable "alerts_topic_arn" {
  description = "ARN of the SNS alerts topic. Use it as the alarm_actions / ok_actions target for CloudWatch alarms and as the subscriber for AWS Budgets."
  type        = string
}

variable "elasticache_replication_group_redis" {
  description = "ID of the ElastiCache (Redis) replication group. Used to identify the cache in CloudWatch alarms and dashboards."
  type        = string
}

variable "rds_cluster_instance_aurora" {
  description = "Identifier of the Aurora cluster instance. Used to identify the database instance in CloudWatch alarms and dashboards."
  type        = list(string)
}

variable "lb_app_arn_suffix" {
  description = "ARN suffix of the application load balancer (for example app/my-alb/50dc6c495c0c9188). Used as the LoadBalancer dimension in CloudWatch alarms."
  type        = string
}

variable "lb_target_group_app_arn_suffix" {
  description = "ARN suffix of the application target group (for example targetgroup/my-tg/73e2d6bc24d8a067). Used as the TargetGroup dimension in CloudWatch alarms."
  type        = string
}
