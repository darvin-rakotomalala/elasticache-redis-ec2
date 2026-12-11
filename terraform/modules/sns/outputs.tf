###########################################
## SNS OUTPUTS
###########################################

output "alerts_topic_arn" {
  description = "ARN of the SNS alerts topic. Use it as the alarm_actions / ok_actions target for CloudWatch alarms and as the subscriber for AWS Budgets."
  value       = aws_sns_topic.alerts.arn
}

output "alerts_topic_name" {
  description = "Name of the SNS alerts topic."
  value       = aws_sns_topic.alerts.name
}

output "alerts_topic_id" {
  description = "ID of the SNS alerts topic (same as its ARN)."
  value       = aws_sns_topic.alerts.id
}

output "alerts_email_subscription_arns" {
  description = "Map of email address to subscription ARN. Subscriptions show as 'PendingConfirmation' until each recipient confirms the email."
  value       = { for email, sub in aws_sns_topic_subscription.alerts_email : email => sub.arn }
}
