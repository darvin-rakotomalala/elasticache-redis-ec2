###########################################
## VPC ENDPOINTS OUTPUTS
###########################################

output "interface_endpoint_ids" {
  description = "Map of interface endpoint service name (ssm, ssmmessages, ec2messages, secretsmanager, logs) to VPC endpoint ID."
  value       = { for k, e in aws_vpc_endpoint.interface : k => e.id }
}

output "interface_endpoint_arns" {
  description = "Map of interface endpoint service name to VPC endpoint ARN."
  value       = { for k, e in aws_vpc_endpoint.interface : k => e.arn }
}

output "interface_endpoint_dns_names" {
  description = "Map of interface endpoint service name to the regional DNS name of the endpoint."
  value       = { for k, e in aws_vpc_endpoint.interface : k => e.dns_entry[0].dns_name }
}

output "interface_endpoint_network_interface_ids" {
  description = "Map of interface endpoint service name to the list of network interface IDs created in the app subnets."
  value       = { for k, e in aws_vpc_endpoint.interface : k => e.network_interface_ids }
}

output "s3_endpoint_id" {
  description = "ID of the S3 gateway endpoint."
  value       = aws_vpc_endpoint.s3.id
}

output "s3_endpoint_arn" {
  description = "ARN of the S3 gateway endpoint."
  value       = aws_vpc_endpoint.s3.arn
}

output "s3_endpoint_prefix_list_id" {
  description = "Prefix list ID of the S3 gateway endpoint. Use it in security group egress rules that must reach S3 through the endpoint."
  value       = aws_vpc_endpoint.s3.prefix_list_id
}
