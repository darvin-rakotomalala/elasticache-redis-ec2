###########################################
## AURORA OUTPUTS
###########################################

output "aurora_cluster_id" {
  description = "ID of the Aurora cluster."
  value       = aws_rds_cluster.aurora.id
}

output "aurora_cluster_identifier" {
  description = "Identifier of the Aurora cluster."
  value       = aws_rds_cluster.aurora.cluster_identifier
}

output "aurora_cluster_arn" {
  description = "ARN of the Aurora cluster."
  value       = aws_rds_cluster.aurora.arn
}

output "aurora_cluster_resource_id" {
  description = "Immutable cluster resource ID. Use it for rds-db:connect IAM policies when IAM database authentication is enabled."
  value       = aws_rds_cluster.aurora.cluster_resource_id
}

output "aurora_writer_endpoint" {
  description = "Cluster (writer) endpoint. Always points to the current writer instance, including after a failover."
  value       = aws_rds_cluster.aurora.endpoint
}

output "aurora_reader_endpoint" {
  description = "Reader endpoint. Load-balances read connections across the reader instances."
  value       = aws_rds_cluster.aurora.reader_endpoint
}

output "aurora_port" {
  description = "Port the Aurora cluster listens on."
  value       = aws_rds_cluster.aurora.port
}

output "aurora_database_name" {
  description = "Name of the initial database created in the cluster."
  value       = aws_rds_cluster.aurora.database_name
}

output "aurora_master_username" {
  description = "Master username of the Aurora cluster."
  value       = aws_rds_cluster.aurora.master_username
}

output "aurora_cluster_parameter_group_name" {
  description = "Name of the cluster parameter group (enforces SSL)."
  value       = aws_rds_cluster_parameter_group.aurora.name
}

output "aurora_instance_ids" {
  description = "Identifiers of the Aurora instances (first one starts as the writer)."
  value       = aws_rds_cluster_instance.aurora[*].identifier
}

output "aurora_instance_arns" {
  description = "ARNs of the Aurora instances."
  value       = aws_rds_cluster_instance.aurora[*].arn
}

output "aurora_instance_endpoints" {
  description = "Per-instance endpoints, in the same order as aurora_instance_ids."
  value       = aws_rds_cluster_instance.aurora[*].endpoint
}

output "aurora_instance_azs" {
  description = "Availability zone of each Aurora instance, in the same order as aurora_instance_ids."
  value       = aws_rds_cluster_instance.aurora[*].availability_zone
}

output "rds_monitoring_role_arn" {
  description = "ARN of the IAM role used for RDS Enhanced Monitoring."
  value       = aws_iam_role.rds_monitoring.arn
}

output "aurora_instance_ids_planned" {
  description = "Aurora instance identifiers as computed from naming_prefix and aurora_reader_count (the writer comes first, then the readers). Known at plan time."
  value       = local.aurora_instance_ids
}
