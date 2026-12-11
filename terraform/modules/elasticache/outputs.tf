###########################################
## ELASTICACHE REDIS OUTPUTS
###########################################

output "redis_replication_group_id" {
  description = "ID of the ElastiCache Redis replication group"
  value       = aws_elasticache_replication_group.redis.id
}

output "redis_replication_group_arn" {
  description = "ARN of the ElastiCache Redis replication group"
  value       = aws_elasticache_replication_group.redis.arn
}

output "redis_configuration_endpoint_address" {
  description = "Configuration endpoint address for cluster-mode-enabled Redis"
  value       = aws_elasticache_replication_group.redis.configuration_endpoint_address
}

output "redis_port" {
  description = "Port on which the Redis cluster accepts connections"
  value       = aws_elasticache_replication_group.redis.port
}

output "redis_engine_version_actual" {
  description = "Actual running Redis engine version"
  value       = aws_elasticache_replication_group.redis.engine_version_actual
}

output "redis_parameter_group_name" {
  description = "Name of the ElastiCache parameter group"
  value       = aws_elasticache_parameter_group.redis.name
}

output "redis_auth_token_secret_arn" {
  description = "ARN of the Secrets Manager secret storing the Redis AUTH token"
  value       = aws_secretsmanager_secret.auth.arn
}

output "redis_auth_token_secret_name" {
  description = "Name of the Secrets Manager secret storing the Redis AUTH token"
  value       = aws_secretsmanager_secret.auth.name
}

output "redis_auth_token" {
  description = "Redis AUTH token value (prefer reading from Secrets Manager at runtime)"
  value       = aws_secretsmanager_secret_version.auth.secret_string
  sensitive   = true
}

output "redis_auth_token_arn" {
  description = "ARN of the Secrets Manager secret storing the Redis AUTH token"
  value       = aws_secretsmanager_secret_version.auth.secret_arn
}
