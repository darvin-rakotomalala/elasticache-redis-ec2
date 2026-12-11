###########################################
## EC2 OUTPUTS
###########################################

output "app_instance_ids" {
  description = "Map of EC2 instance IDs keyed by instance role (writer, reader)."
  value       = { for k, inst in aws_instance.app : k => inst.id }
}

output "app_instance_arns" {
  description = "Map of EC2 instance ARNs keyed by instance role (writer, reader)."
  value       = { for k, inst in aws_instance.app : k => inst.arn }
}

output "app_private_ips" {
  description = "Map of private IPv4 addresses for the EC2 instances keyed by role."
  value       = { for k, inst in aws_instance.app : k => inst.private_ip }
}

output "app_availability_zones" {
  description = "Map of Availability Zones where each EC2 instance is running."
  value       = { for k, inst in aws_instance.app : k => inst.availability_zone }
}

output "app_subnet_ids" {
  description = "Map of subnet IDs where each EC2 instance is placed."
  value       = { for k, inst in aws_instance.app : k => inst.subnet_id }
}

output "ami_id" {
  description = "AMI ID selected for the EC2 instances."
  value       = data.aws_ami.al2023.id
}

output "ami_name" {
  description = "Name of the Amazon Linux 2023 AMI selected."
  value       = data.aws_ami.al2023.name
}

output "app_instances" {
  description = "Fixed writer/reader instances."
  value = {
    for k, i in aws_instance.app : k => {
      id          = i.id
      private_ip  = i.private_ip
      ssm_session = "aws ssm start-session --target ${i.id}"
    }
  }
}
