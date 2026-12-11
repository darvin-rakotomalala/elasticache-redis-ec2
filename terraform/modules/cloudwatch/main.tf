############################################
# CLOUDWATCH
############################################

# All log groups are KMS-encrypted with an explicit retention.
resource "aws_cloudwatch_log_group" "slow_log" {
  name              = var.data_local_log_group_slow
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_cloudwatch_log_group" "engine_log" {
  name              = var.data_local_log_group_engine
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_cloudwatch_log_group" "app" {
  name              = var.data_local_log_group_app
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_cloudwatch_log_group" "flow" {
  name              = var.data_local_log_group_flow
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

# RDS exports PostgreSQL logs to this fixed name. Creating it first gives us KMS encryption and retention.
resource "aws_cloudwatch_log_group" "aurora_postgresql" {
  name              = var.data_local_log_group_aurora
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}
