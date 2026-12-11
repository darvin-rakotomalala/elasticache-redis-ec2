###########################################
## VPC ENDPOINTS
###########################################

# Interface endpoints (SSM, Session Manager, Secrets Manager, CloudWatch Logs) + S3 gateway endpoint.
# No ElastiCache endpoint: clients talk to the cache nodes directly; the endpoint is only needed for the
# ElastiCache management API.
locals {
  interface_endpoints = toset(["ssm", "ssmmessages", "ec2messages", "secretsmanager", "logs"])
}

resource "aws_vpc_endpoint" "interface" {
  for_each = local.interface_endpoints

  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${var.primary_region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = var.app_subnet_ids
  security_group_ids  = [var.vpce_security_group_id]

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-${each.key}"
  })
}

############################################################################
# S3 gateway endpoint with endpoint policy (spec 8.3)
############################################################################
data "aws_iam_policy_document" "s3_endpoint" {
  statement {
    sid       = "AllowArtifactBucketToApplicationRole"
    actions   = ["s3:GetObject", "s3:ListBucket"]
    resources = [var.jar_artifacts_bucket_arn, "${var.jar_artifacts_bucket_arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:PrincipalArn"
      values   = [var.app_role_arn]
    }
  }

  # Amazon Linux 2023 serves its dnf repositories from an AWS-owned bucket that is reached through this
  # endpoint too; without this statement the package installation in user_data fails.
  statement {
    sid     = "AllowAmazonLinuxRepositories"
    actions = ["s3:GetObject"]
    resources = concat(
      ["arn:aws:s3:::al2023-repos-${var.primary_region}-de612dc2/*"],
      var.s3_endpoint_extra_resource_arns,
    )

    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${var.primary_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = var.app_route_table_ids
  policy            = data.aws_iam_policy_document.s3_endpoint.json

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-s3"
  })
}
