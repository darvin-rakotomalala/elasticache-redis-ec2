###########################################
## S3 VARIABLES
###########################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "kms_key_arn" {
  description = "ARN of the customer-managed KMS key. Use this for kms_key_id / kms_key_arn arguments on dependent resources."
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "jar_bucket_name" {
  description = "Name of the S3 bucket that stores the Spring Boot JAR artifact"
  type        = string
}

variable "iam_role_ec2_app_arn" {
  description = "ARN of IAM Role EC2 App"
  type        = string
}

variable "jar_local_path" {
  description = "Path to the built JAR on the machine running terraform apply"
  type        = string
}

variable "jar_object_key" {
  description = "S3 key of the JAR. Must match JAR_NAME in the workflow and user_data.sh"
  type        = string
}
