###########################################
## SSM PARAMETER STORE OUTPUTS
###########################################

output "ssm_redis_endpoint_parameter_name" {
  description = "Name of the SSM parameter holding the Redis configuration endpoint."
  value       = aws_ssm_parameter.redis_endpoint.name
}

output "ssm_redis_endpoint_parameter_arn" {
  description = "ARN of the SSM parameter holding the Redis configuration endpoint. Use it to scope ssm:GetParameter in IAM policies."
  value       = aws_ssm_parameter.redis_endpoint.arn
}

output "ssm_redis_port_parameter_name" {
  description = "Name of the SSM parameter holding the Redis port."
  value       = aws_ssm_parameter.redis_port.name
}

output "ssm_redis_port_parameter_arn" {
  description = "ARN of the SSM parameter holding the Redis port."
  value       = aws_ssm_parameter.redis_port.arn
}

output "ssm_db_writer_endpoint_parameter_name" {
  description = "Name of the SSM parameter holding the Aurora writer endpoint."
  value       = aws_ssm_parameter.db_writer_endpoint.name
}

output "ssm_db_writer_endpoint_parameter_arn" {
  description = "ARN of the SSM parameter holding the Aurora writer endpoint."
  value       = aws_ssm_parameter.db_writer_endpoint.arn
}

output "ssm_db_reader_endpoint_parameter_name" {
  description = "Name of the SSM parameter holding the Aurora reader endpoint."
  value       = aws_ssm_parameter.db_reader_endpoint.name
}

output "ssm_db_reader_endpoint_parameter_arn" {
  description = "ARN of the SSM parameter holding the Aurora reader endpoint."
  value       = aws_ssm_parameter.db_reader_endpoint.arn
}

output "ssm_parameter_arns" {
  description = "List of all SSM parameter ARNs created here, for use as the resources of an ssm:GetParameter* IAM statement."
  value = [
    aws_ssm_parameter.redis_endpoint.arn,
    aws_ssm_parameter.redis_port.arn,
    aws_ssm_parameter.db_writer_endpoint.arn,
    aws_ssm_parameter.db_reader_endpoint.arn,
  ]
}
