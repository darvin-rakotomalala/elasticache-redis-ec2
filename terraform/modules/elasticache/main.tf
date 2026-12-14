###########################################
## ELASTICACHE REDIS
###########################################

resource "aws_secretsmanager_secret" "auth" {
  name                    = "${var.naming_prefix}/redis/auth-token-password"
  description             = "ElastiCache for Redis AUTH token"
  kms_key_id              = var.kms_key_arn
  recovery_window_in_days = var.environment == "prod" ? 30 : 0
  #checkov:skip=CKV2_AWS_57: Automatic rotation of the AUTH token is a documented hardening step (auth_token_update_strategy ROTATE/SET or Redis RBAC)
}

resource "aws_secretsmanager_secret_version" "auth" {
  secret_id     = aws_secretsmanager_secret.auth.id
  secret_string = random_password.auth.result
}

# Custom group instead of default.redis7.cluster.on: explicit and reviewable.
resource "aws_elasticache_parameter_group" "redis" {
  name        = "${var.naming_prefix}-redis7-cluster"
  family      = "redis7"
  description = "Cluster-mode-enabled parameter group for ${var.naming_prefix}"

  parameter {
    name  = "cluster-enabled"
    value = "yes"
  }
}

resource "aws_elasticache_replication_group" "redis" {
  replication_group_id = var.naming_prefix
  description          = "ElastiCache for Redis for ${var.naming_prefix}"

  engine               = "redis"
  engine_version       = var.engine_version
  node_type            = var.node_type # current-generation Graviton (cache.t2.* is previous generation)
  port                 = 6379
  parameter_group_name = aws_elasticache_parameter_group.redis.name
  subnet_group_name    = var.elasticache_subnet_group_name
  security_group_ids   = [var.redis_security_group_id]

  num_node_groups            = var.num_node_groups
  replicas_per_node_group    = var.replicas_per_node_group
  automatic_failover_enabled = true
  multi_az_enabled           = true

  at_rest_encryption_enabled = true
  kms_key_id                 = var.kms_key_arn
  transit_encryption_enabled = true
  transit_encryption_mode    = "required"
  auth_token                 = aws_secretsmanager_secret_version.auth.secret_string
  # Zero-downtime token rotation later: set auth_token_update_strategy = "ROTATE", apply, then "SET".

  snapshot_retention_limit   = var.redis_snapshot_retention_days
  snapshot_window            = "03:00-04:00"
  maintenance_window         = "sun:05:00-sun:06:00" # must not overlap the snapshot window
  auto_minor_version_upgrade = true
  apply_immediately          = var.apply_immediately

  final_snapshot_identifier = var.environment == "prod" ? "${var.naming_prefix}-redis-final" : null

  log_delivery_configuration {
    destination      = var.log_group_slow_name
    destination_type = "cloudwatch-logs"
    log_format       = "json"
    log_type         = "slow-log"
  }

  log_delivery_configuration {
    destination      = var.log_group_engine_name
    destination_type = "cloudwatch-logs"
    log_format       = "json"
    log_type         = "engine-log"
  }

  # Add lifecycle { prevent_destroy = true } here for production if desired.

  depends_on = [
    var.log_group_slow_name,
    var.log_group_engine_name,
  ]
}
