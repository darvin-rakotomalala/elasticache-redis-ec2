###########################################
## VPC ENDPOINTS VARIABLES
###########################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "vpc_id" {
  description = "ID of the VPC."
  type        = string
}

variable "primary_region" {
  description = "Primary region"
  type        = string
}

variable "app_subnet_ids" {
  description = "IDs of the app (private, NAT egress) subnets."
  type        = list(string)
}

variable "vpce_security_group_id" {
  description = "ID of the interface VPC endpoints security group."
  type        = string
}

variable "jar_artifacts_bucket_arn" {
  description = "ARN of the S3 bucket storing the Spring Boot JAR artifact"
  type        = string
}

variable "app_role_arn" {
  description = "ARN of IAM Role EC2 App"
  type        = string
}

variable "s3_endpoint_extra_resource_arns" {
  description = "Extra S3 object ARNs (e.g. arn:aws:s3:::amazon-ssm-us-east-1/*) the S3 gateway endpoint policy must allow for anonymous reads."
  type        = list(string)
}

variable "app_route_table_ids" {
  description = "IDs of the per-AZ app route tables, ordered by AZ index."
  type        = list(string)
}
