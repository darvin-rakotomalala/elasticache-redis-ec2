###########################################
## SECURITY GROUPS VARIABLES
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

variable "alb_ingress_cidrs" {
  description = "CIDR blocks allowed to reach the ALB on 80/443. Narrow this (CDN / corporate ranges) where the site is not public."
  type        = list(string)
}

variable "app_port" {
  description = "Port the application listens on; target of the ALB."
  type        = number
}

variable "allowed_security_group_ids" {
  description = "Additional security groups allowed to reach Redis on 6379."
  type        = list(string)
}

variable "data_prefix_list_s3_id" {
  type        = string
  description = "ID of the AWS-managed S3 prefix list (e.g. pl-xxxxxxxx) for the region, used to allow S3 traffic in security group and NACL rules."
}
