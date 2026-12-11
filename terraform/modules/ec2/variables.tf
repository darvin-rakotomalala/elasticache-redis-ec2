###########################################
## EC2 VARIABLES
###########################################

variable "primary_region" {
  description = "Primary region"
  type        = string
}

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "app_instance_type" {
  description = "EC2 application instance type."
  type        = string
}

variable "app_subnet_ids" {
  description = "IDs of the app (private, NAT egress) subnets."
  type        = list(string)
}

variable "app_security_group_id" {
  description = "ID of the EC2 application tier security group."
  type        = string
}

variable "app_instance_profile_name" {
  description = "Name of the IAM instance profile attached to the application EC2 instances, as output by the IAM module (app_instance_profile_name)."
  type        = string
}

variable "app_nat_route_ids" {
  description = "Map of app route table 0.0.0.0/0 NAT route IDs keyed by AZ index."
  type        = map(string)
}

variable "s3_endpoint_id" {
  description = "ID of the S3 gateway endpoint."
  type        = string
}

variable "interface_endpoint_ids" {
  description = "Map of interface endpoint service name (ssm, ssmmessages, ec2messages, secretsmanager, logs) to VPC endpoint ID."
  type        = map(string)
}

variable "iam_role_policy_attachment_app_access" {
  description = "ID of the IAM role policy attachment that grants the app-access policy to the application role. Passed in so that resources using the role are only created after the policy is attached."
  type        = string
}

variable "ssm_redis_endpoint_parameter_name" {
  description = "Name of the SSM parameter holding the Redis configuration endpoint."
  type        = string
}

variable "ssm_db_writer_endpoint_parameter_name" {
  description = "Name of the SSM parameter holding the Aurora writer endpoint."
  type        = string
}

variable "ssm_redis_port_parameter_name" {
  description = "Name of the SSM parameter holding the Redis port."
  type        = string
}

variable "redis_auth_token_secret_name" {
  description = "Name of the Secrets Manager secret storing the Redis AUTH token"
  type        = string
}

variable "log_group_app_name" {
  description = "Name of the application CloudWatch log group."
  type        = string
}

variable "jar_artifacts_bucket" {
  description = "Name of the S3 bucket storing the Spring Boot JAR artifact"
  type        = string
}
