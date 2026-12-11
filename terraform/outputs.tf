############################################
# MAIN OUTPUTS
############################################

output "iam_role_terraform_execution_arn" {
  description = "IAM role terraform execution ARN"
  value       = module.iam.iam_role_terraform_execution_arn
}

output "ec2_instance_ids" {
  description = "Instance IDs of EC2 server (use these to start an SSM session)"
  value       = module.ec2.app_instance_ids
}

output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer"
  value       = module.alb.alb_dns_name
}

output "ssm_connect_commands" {
  description = "AWS CLI commands to open a Session Manager shell on each instance"
  value = [
    for id in module.ec2.app_instance_ids :
    "aws ssm start-session --target ${id} --region ${var.primary_region}"
  ]
}

output "kms_key_arn" {
  description = "ARN of the customer-managed KMS key. Use this for kms_key_id / kms_key_arn arguments on dependent resources."
  value       = module.kms.kms_key_arn
}

output "jar_artifacts_bucket_name" {
  description = "Name of the S3 bucket storing the Spring Boot JAR artifact"
  value       = module.s3.jar_artifacts_bucket_name
}

output "db_credentials_secret_name" {
  description = "Name of the Secrets Manager secret holding the RDS master credentials"
  value       = module.secrets.db_credentials_secret_name
}

output "redis_configuration_endpoint_address" {
  description = "Configuration endpoint address for cluster-mode-enabled Redis"
  value       = module.elasticache.redis_configuration_endpoint_address
}

output "redis_port" {
  description = "Port on which the Redis cluster accepts connections"
  value       = module.elasticache.redis_port
}

output "aurora_writer_endpoint" {
  description = "Cluster (writer) endpoint. Always points to the current writer instance, including after a failover."
  value       = module.aurora.aurora_writer_endpoint
}

output "aurora_reader_endpoint" {
  description = "Reader endpoint. Load-balances read connections across the reader instances."
  value       = module.aurora.aurora_reader_endpoint
}

output "aurora_port" {
  description = "Port the Aurora cluster listens on."
  value       = module.aurora.aurora_port
}

output "aurora_database_name" {
  description = "Name of the initial database created in the cluster."
  value       = module.aurora.aurora_database_name
}

output "ssm_port_forward_commands" {
  description = "AWS CLI commands to open an SSM port-forwarding session from your laptop to the RDS primary, via each private EC2 host"
  value = [
    for id in module.ec2.app_instance_ids :
    "aws ssm start-session --target ${id} --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters '{\"host\":[\"${module.aurora.aurora_writer_endpoint}\"],\"portNumber\":[\"${module.aurora.aurora_port}\"],\"localPortNumber\":[\"4898\"]}'"
  ]
}

output "log_group_app_name" {
  description = "Name of the application CloudWatch log group."
  value       = module.cloudwatch.log_group_app_name
}
