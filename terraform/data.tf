############################################
# Account/partition/region lookups
############################################

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_availability_zones" "available" {
  state = "available"
}

# Managed prefix list of the regional S3 service (used by the S3 gateway endpoint path)
data "aws_prefix_list" "s3" {
  name = "com.amazonaws.${var.primary_region}.s3"
}

# Account that delivers ALB access logs in this region
data "aws_elb_service_account" "main" {}

locals {
  name = local.naming_prefix

  # CloudWatch log group names (fixed names where a service requires them)
  log_group_slow   = "/elasticache/${local.name}/slow-log"
  log_group_engine = "/elasticache/${local.name}/engine-log"
  log_group_app    = "/aws/ec2/${local.name}/app-tier"
  log_group_flow   = "/aws/vpc/${local.name}/flow-logs"
  # RDS exports PostgreSQL logs to exactly this name
  log_group_aurora = "/aws/rds/cluster/${local.name}-aurora/postgresql"

  # Parameter / secret paths follow the spec: /<env>/<name>/...
  ssm_prefix = "/${var.environment}/${var.project_name}"

  # Log group ARNs built from names (not from module.cloudwatch outputs) to avoid the kms <-> cloudwatch cycle
  log_group_slow_arn   = "arn:aws:logs:${var.primary_region}:${data.aws_caller_identity.current.account_id}:log-group:${local.log_group_slow}"
  log_group_engine_arn = "arn:aws:logs:${var.primary_region}:${data.aws_caller_identity.current.account_id}:log-group:${local.log_group_engine}"
}
