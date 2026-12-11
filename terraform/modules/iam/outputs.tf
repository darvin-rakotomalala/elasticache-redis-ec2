###########################################
## IAM OUTPUTS
###########################################

output "iam_role_terraform_execution_arn" {
  description = "IAM role terraform execution ARN"
  value       = aws_iam_role.terraform_execution.arn
}

output "app_role_arn" {
  description = "ARN of the application IAM role assumed by the EC2 instances."
  value       = aws_iam_role.app.arn
}

output "app_instance_profile_name" {
  description = "Name of the instance profile to attach to the application EC2 instances / launch template."
  value       = aws_iam_instance_profile.app.name
}

output "app_role_id" {
  description = "Unique ID of the application IAM role."
  value       = aws_iam_role.app.unique_id
}

output "instance_profile_arn" {
  description = "ARN of the instance profile to attach to the application EC2 instances / launch template."
  value       = aws_iam_instance_profile.app.arn
}

output "app_access_policy_arn" {
  description = "ARN of the least-privilege app-access policy (SSM parameters, secrets, artifacts, logs)."
  value       = aws_iam_policy.app_access.arn
}

output "app_access_policy_name" {
  description = "Name of the least-privilege app-access policy."
  value       = aws_iam_policy.app_access.name
}

output "app_access_policy_attachment_id" {
  description = "ID of the app-access policy attachment on the application role."
  value       = aws_iam_role_policy_attachment.app_access.id
}
