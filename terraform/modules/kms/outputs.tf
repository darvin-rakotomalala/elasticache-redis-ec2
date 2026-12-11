###########################################
## KMS OUTPUTS
###########################################

output "kms_key_id" {
  description = "ID of the customer-managed KMS key (Redis, Aurora, CloudWatch logs, Secrets Manager, SNS)."
  value       = aws_kms_key.main.key_id
}

output "kms_key_arn" {
  description = "ARN of the customer-managed KMS key. Use this for kms_key_id / kms_key_arn arguments on dependent resources."
  value       = aws_kms_key.main.arn
}

output "kms_alias_name" {
  description = "Alias name of the KMS key."
  value       = aws_kms_alias.main.name
}

output "kms_alias_arn" {
  description = "ARN of the KMS key alias."
  value       = aws_kms_alias.main.arn
}

output "kms_log_group_arn_patterns" {
  description = "Log group ARN patterns the KMS key policy permits CloudWatch Logs to encrypt. Log groups must match one of these to use the key."
  value       = local.log_group_arn_patterns
}
