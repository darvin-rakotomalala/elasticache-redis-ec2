###########################################
## CLOUDWATCH OUTPUTS
###########################################

output "log_group_slow_name" {
  description = "Name of the Redis slow log CloudWatch log group."
  value       = aws_cloudwatch_log_group.slow_log.name
}

output "log_group_slow_arn" {
  description = "ARN of the Redis slow log CloudWatch log group."
  value       = aws_cloudwatch_log_group.slow_log.arn
}

output "log_group_engine_name" {
  description = "Name of the Redis engine log CloudWatch log group."
  value       = aws_cloudwatch_log_group.engine_log.name
}

output "log_group_engine_arn" {
  description = "ARN of the Redis engine log CloudWatch log group."
  value       = aws_cloudwatch_log_group.engine_log.arn
}

output "log_group_app_name" {
  description = "Name of the application CloudWatch log group."
  value       = aws_cloudwatch_log_group.app.name
}

output "log_group_app_arn" {
  description = "ARN of the application CloudWatch log group. Use it to scope logs:PutLogEvents in the instance role."
  value       = aws_cloudwatch_log_group.app.arn
}

output "log_group_flow_name" {
  description = "Name of the VPC flow log CloudWatch log group."
  value       = aws_cloudwatch_log_group.flow.name
}

output "log_group_flow_arn" {
  description = "ARN of the VPC flow log CloudWatch log group. Use it as the log_destination of the aws_flow_log resource."
  value       = aws_cloudwatch_log_group.flow.arn
}

output "log_group_aurora_postgresql_name" {
  description = "Name of the Aurora PostgreSQL CloudWatch log group."
  value       = aws_cloudwatch_log_group.aurora_postgresql.name
}

output "log_group_aurora_postgresql_arn" {
  description = "ARN of the Aurora PostgreSQL CloudWatch log group."
  value       = aws_cloudwatch_log_group.aurora_postgresql.arn
}

output "log_group_arns" {
  description = "List of all CloudWatch log group ARNs created here."
  value = [
    aws_cloudwatch_log_group.slow_log.arn,
    aws_cloudwatch_log_group.engine_log.arn,
    aws_cloudwatch_log_group.app.arn,
    aws_cloudwatch_log_group.flow.arn,
    aws_cloudwatch_log_group.aurora_postgresql.arn,
  ]
}
