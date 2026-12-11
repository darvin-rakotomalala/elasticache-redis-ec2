###########################################
## ALB VARIABLES
###########################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "alb_access_logs_enabled" {
  description = "Deliver ALB access logs to a dedicated, encrypted S3 bucket."
  type        = bool
}

variable "log_retention_days" {
  description = "Retention of every CloudWatch log group. Use 365 where a scanner (CKV_AWS_338) or compliance requires it."
  type        = number
}

variable "current_account_id" {
  description = "Current account ID"
  type        = string
}

variable "data_elb_service_account_main_arn" {
  description = "ARN of the AWS-managed Elastic Load Balancing service account for the primary region (from the aws_elb_service_account data source). Used as the principal in S3 bucket policies that allow the load balancer to write access logs."
  type        = string
}

variable "alb_security_group_id" {
  description = "ID of the Application Load Balancer security group."
  type        = string
}

variable "public_subnet_ids" {
  description = "IDs of the public subnets."
  type        = list(string)
}

variable "app_port" {
  description = "Port the application listens on; target of the ALB."
  type        = number
}

variable "vpc_id" {
  description = "ID of the VPC."
  type        = string
}

variable "health_check_path" {
  description = "ALB target group health check path."
  type        = string
}

variable "instance_app" {
  description = "Map of role to application EC2 instance ID, registered as load balancer targets."
  type        = map(string)
}

variable "acm_certificate_arn" {
  description = "ACM certificate ARN for the HTTPS listener. Leave empty to serve HTTP only."
  type        = string
}
