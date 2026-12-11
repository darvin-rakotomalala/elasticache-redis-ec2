############################################
# MAIN VARIABLES
############################################

variable "primary_region" {
  description = "Primary region"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "project_name" {
  description = "Project name"
  type        = string
}

variable "team_name" {
  description = "Team name"
  type        = string
}

variable "cost_center" {
  description = "Cost center"
  type        = string
}

variable "compliance" {
  description = "Compliance"
  type        = string
}

variable "bucket_name" {
  description = "Bucket name"
  type        = string
}

variable "github_org" {
  description = "GitHub organization"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository"
  type        = string
}

variable "jar_bucket_name" {
  description = "Name of the S3 bucket that stores the Spring Boot JAR artifact"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR for the VPC. Must be a /16: subnets are carved as /24 per tier and AZ (see data.tf)."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && tonumber(split("/", var.vpc_cidr)[1]) == 16
    error_message = "vpc_cidr must be a valid /16 CIDR block."
  }
}

variable "single_nat_gateway" {
  description = "Use one NAT Gateway for all AZs (cheaper, dev only). false = one NAT Gateway per AZ (AZ-independent egress)."
  type        = bool
}

variable "alarm_email_addresses" {
  description = "E-mail addresses subscribed to the new SNS topic (ignored when alarm_sns_topic_arn is set). Each address must confirm the subscription."
  type        = list(string)
}

variable "alb_ingress_cidrs" {
  description = "CIDR blocks allowed to reach the ALB on 80/443. Narrow this (CDN / corporate ranges) where the site is not public."
  type        = list(string)
}

variable "app_port" {
  description = "Port the application listens on; target of the ALB."
  type        = number
}

variable "allowed_security_group_ids" {
  description = "Additional security groups allowed to reach Redis on 6379."
  type        = list(string)
}

variable "s3_endpoint_extra_resource_arns" {
  description = "Extra S3 object ARNs (e.g. arn:aws:s3:::amazon-ssm-us-east-1/*) the S3 gateway endpoint policy must allow for anonymous reads."
  type        = list(string)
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

variable "apply_immediately" {
  description = "Apply ElastiCache / Aurora modifications immediately instead of in the next maintenance window. Keep false in prod."
  type        = bool
}

variable "app_instance_type" {
  description = "EC2 application instance type."
  type        = string
}

variable "log_retention_days" {
  description = "Retention of every CloudWatch log group. Use 365 where a scanner (CKV_AWS_338) or compliance requires it."
  type        = number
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

variable "master_username" {
  description = "Master username for the Aurora cluster"
  type        = string
}

variable "alb_access_logs_enabled" {
  description = "Deliver ALB access logs to a dedicated, encrypted S3 bucket."
  type        = bool
}

variable "health_check_path" {
  description = "ALB target group health check path."
  type        = string
}

variable "jar_local_path" {
  description = "Path to the built JAR on the machine running terraform apply"
  type        = string
}

variable "jar_object_key" {
  description = "S3 key of the JAR. Must match JAR_NAME in the workflow and user_data.sh"
  type        = string
}

variable "acm_certificate_arn" {
  description = "ACM certificate ARN for the HTTPS listener. Leave empty to serve HTTP only."
  type        = string
}
