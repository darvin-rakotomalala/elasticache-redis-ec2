###########################################
## SECURITY GROUPS OUTPUTS
###########################################

output "alb_security_group_id" {
  description = "ID of the Application Load Balancer security group."
  value       = aws_security_group.alb.id
}

output "app_security_group_id" {
  description = "ID of the EC2 application tier security group."
  value       = aws_security_group.app.id
}

output "redis_security_group_id" {
  description = "ID of the ElastiCache for Redis security group."
  value       = aws_security_group.redis.id
}

output "aurora_security_group_id" {
  description = "ID of the Aurora PostgreSQL security group."
  value       = aws_security_group.aurora.id
}

output "rotation_security_group_id" {
  description = "ID of the Secrets Manager rotation function security group."
  value       = aws_security_group.rotation.id
}

output "vpce_security_group_id" {
  description = "ID of the interface VPC endpoints security group."
  value       = aws_security_group.vpce.id
}

output "security_group_ids" {
  description = "Map of all security group IDs by role."
  value = {
    alb      = aws_security_group.alb.id
    app      = aws_security_group.app.id
    redis    = aws_security_group.redis.id
    aurora   = aws_security_group.aurora.id
    rotation = aws_security_group.rotation.id
    vpce     = aws_security_group.vpce.id
  }
}

output "security_group_arns" {
  description = "Map of all security group ARNs by role."
  value = {
    alb      = aws_security_group.alb.arn
    app      = aws_security_group.app.arn
    redis    = aws_security_group.redis.arn
    aurora   = aws_security_group.aurora.arn
    rotation = aws_security_group.rotation.arn
    vpce     = aws_security_group.vpce.arn
  }
}

