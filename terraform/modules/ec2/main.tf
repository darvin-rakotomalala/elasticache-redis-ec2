###########################################
## EC2
###########################################

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  # Fixed writer/reader instances of the spec, in different AZs
  app_instances = {
    writer = { subnet_index = 0 }
    reader = { subnet_index = 1 }
  }
}

# Private subnets, no public IP, no SSH: access is through SSM Session Manager only.
resource "aws_instance" "app" {
  for_each = local.app_instances

  ami                         = data.aws_ami.al2023.id
  instance_type               = var.app_instance_type
  subnet_id                   = var.app_subnet_ids[each.value.subnet_index]
  vpc_security_group_ids      = [var.app_security_group_id]
  iam_instance_profile        = var.app_instance_profile_name
  associate_public_ip_address = false
  ebs_optimized               = true
  monitoring                  = true
  # user_data                   = file("${path.module}/user_data.sh")

  user_data = templatefile("${path.module}/user_data.tpl",
    {
      Region                 = var.primary_region,
      elasticache_ep         = var.ssm_redis_endpoint_parameter_name,
      elasticache_ep_port    = var.ssm_redis_port_parameter_name,
      elasticache_auth_token = var.redis_auth_token_secret_name
      app_log_group          = var.log_group_app_name
      artifact_bucket        = var.jar_artifacts_bucket
  })
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true
  }

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-${each.key}",
    Role = each.key
  })

  # user_data downloads packages and the JAR: NAT route, S3 endpoint and the app policy must exist first
  depends_on = [
    var.app_nat_route_ids,
    var.s3_endpoint_id,
    var.interface_endpoint_ids,
    var.iam_role_policy_attachment_app_access,
    var.ssm_redis_endpoint_parameter_name,
    var.ssm_db_writer_endpoint_parameter_name,
  ]

  lifecycle {
    ignore_changes = [ami] # pin or update the AMI deliberately
  }
}
