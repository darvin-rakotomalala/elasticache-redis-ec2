###########################################
## NACLs VARIABLES
###########################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "app_port" {
  description = "Port the application listens on; target of the ALB."
  type        = number
}

variable "vpc_cidr" {
  description = "CIDR for the VPC. Must be a /16: subnets are carved as /24 per tier and AZ (see data.tf)."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && tonumber(split("/", var.vpc_cidr)[1]) == 16
    error_message = "vpc_cidr must be a valid /16 CIDR block."
  }
}

variable "vpc_id" {
  description = "ID of the VPC."
  type        = string
}

variable "app_subnet_ids" {
  description = "IDs of the app (private, NAT egress) subnets."
  type        = list(string)
}
