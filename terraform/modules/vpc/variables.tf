###########################################
## VPC VARIABLES
###########################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "vpc_cidr" {
  description = "CIDR for the VPC. Must be a /16: subnets are carved as /24 per tier and AZ (see data.tf)."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && tonumber(split("/", var.vpc_cidr)[1]) == 16
    error_message = "vpc_cidr must be a valid /16 CIDR block."
  }
}

variable "single_nat_gateway" {
  description = "Use one NAT Gateway for all AZs (cheaper, dev only). false = one NAT Gateway per AZ (AZ-independent egress)."
  type        = bool
}

variable "current_account_id" {
  description = "Current account ID"
  type        = string
}

variable "data_azs_name" {
  description = "List of availability zone names to deploy subnets into."
  type        = list(string)
}

variable "cloudwatch_log_group_flow_arn" {
  description = "ARN of CloudWatch log group VPC flow"
  type        = string
}
