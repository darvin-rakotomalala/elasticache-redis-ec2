###########################################
## ALB OUTPUTS
###########################################

output "alb_id" {
  description = "ID/ARN of the Application Load Balancer"
  value       = aws_lb.app.id
}

output "alb_arn" {
  description = "ARN of the Application Load Balancer"
  value       = aws_lb.app.arn
}

output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer"
  value       = aws_lb.app.dns_name
}

output "alb_zone_id" {
  description = "Canonical hosted zone ID of the Application Load Balancer (for Route 53 alias records)"
  value       = aws_lb.app.zone_id
}

output "alb_target_group_arn" {
  description = "ARN of the ALB target group"
  value       = aws_lb_target_group.app.arn
}

output "alb_http_listener_arn" {
  description = "ARN of the HTTP (port 80) listener"
  value       = aws_lb_listener.http.arn
}

# Uncomment once aws_lb_listener.https is enabled:
# output "alb_https_listener_arn" {
#   description = "ARN of the HTTPS (port 443) listener"
#   value       = aws_lb_listener.https.arn
# }

output "alb_logs_bucket_id" {
  description = "Name/ID of the ALB access-log S3 bucket (null when access logging is disabled)"
  value       = try(aws_s3_bucket.alb_logs[0].id, null)
}

output "alb_logs_bucket_arn" {
  description = "ARN of the ALB access-log S3 bucket (null when access logging is disabled)"
  value       = try(aws_s3_bucket.alb_logs[0].arn, null)
}

output "lb_app_arn_suffix" {
  description = "ARN suffix of the Application Load Balancer (used for CloudWatch metrics)"
  value       = aws_lb.app.arn_suffix
}

output "lb_target_group_app_arn_suffix" {
  description = "ARN suffix of the ALB target group (used for CloudWatch metrics)"
  value       = aws_lb_target_group.app.arn_suffix
}

output "target_group_arn" {
  description = "ARN suffix of the ALB target group"
  value       = aws_lb_target_group.app.arn
}
