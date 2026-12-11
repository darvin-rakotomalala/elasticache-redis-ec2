###########################################
## SECURITY GROUPS
###########################################

resource "aws_security_group" "alb" {
  name_prefix = "${var.naming_prefix}-alb-"
  description = "Public Application Load Balancer"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "app" {
  name_prefix = "${var.naming_prefix}-app-"
  description = "EC2 application tier"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "redis" {
  name_prefix = "${var.naming_prefix}-redis-"
  description = "ElastiCache for Redis cluster"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "aurora" {
  name_prefix = "${var.naming_prefix}-aurora-"
  description = "Aurora PostgreSQL cluster"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "rotation" {
  name_prefix = "${var.naming_prefix}-rotation-"
  description = "Secrets Manager rotation function for Aurora"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "vpce" {
  name_prefix = "${var.naming_prefix}-vpce-"
  description = "Interface VPC endpoints"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }
}

############################################################################
# alb-sg
############################################################################
locals {
  alb_ingress = {
    for p in setproduct([80, 443], var.alb_ingress_cidrs) :
    "${p[0]}-${p[1]}" => { port = p[0], cidr = p[1] }
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_public" {
  for_each = local.alb_ingress

  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
  description       = each.value.port == 80 ? "HTTP (redirected to HTTPS)" : "HTTPS"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  description                  = "Forward to application tier"
}

############################################################################
# ec2-app-sg  (no SSH rule: access is through SSM Session Manager only)
############################################################################
resource "aws_vpc_security_group_ingress_rule" "app_from_alb" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  description                  = "Application traffic from the load balancer"
}

resource "aws_vpc_security_group_egress_rule" "app_to_redis" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.redis.id
  ip_protocol                  = "tcp"
  from_port                    = 6379
  to_port                      = 6379
  description                  = "Redis from application"
}

resource "aws_vpc_security_group_egress_rule" "app_to_aurora" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.aurora.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "PostgreSQL to Aurora"
}

resource "aws_vpc_security_group_egress_rule" "app_to_vpce" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.vpce.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "AWS APIs through VPC endpoints"
}

# Keeps S3 (JAR, dnf repositories) reachable even after the NAT rule below is removed (baked AMI).
resource "aws_vpc_security_group_egress_rule" "app_to_s3" {
  security_group_id = aws_security_group.app.id
  prefix_list_id    = var.data_prefix_list_s3_id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "S3 through the gateway endpoint"
}

resource "aws_vpc_security_group_egress_rule" "app_to_internet" {
  security_group_id = aws_security_group.app.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "Package installation through NAT (remove if using a baked AMI)"
}

############################################################################
# redis-sg  (no egress)
############################################################################
resource "aws_vpc_security_group_ingress_rule" "redis_from_app" {
  security_group_id            = aws_security_group.redis.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 6379
  to_port                      = 6379
  description                  = "Redis from application"
}

resource "aws_vpc_security_group_ingress_rule" "redis_from_allowed" {
  for_each = toset(var.allowed_security_group_ids)

  security_group_id            = aws_security_group.redis.id
  referenced_security_group_id = each.value
  ip_protocol                  = "tcp"
  from_port                    = 6379
  to_port                      = 6379
  description                  = "Redis from additional allowed security group"
}

############################################################################
# aurora-sg  (no egress)
############################################################################
resource "aws_vpc_security_group_ingress_rule" "aurora_from_app" {
  security_group_id            = aws_security_group.aurora.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "PostgreSQL from application"
}

resource "aws_vpc_security_group_ingress_rule" "aurora_from_rotation" {
  security_group_id            = aws_security_group.aurora.id
  referenced_security_group_id = aws_security_group.rotation.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "PostgreSQL from the rotation function"
}

############################################################################
# rotation-sg  (no ingress: the function is invoked by Secrets Manager, not over the network)
############################################################################
resource "aws_vpc_security_group_egress_rule" "rotation_to_aurora" {
  security_group_id            = aws_security_group.rotation.id
  referenced_security_group_id = aws_security_group.aurora.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "Rotation function connects to Aurora"
}

resource "aws_vpc_security_group_egress_rule" "rotation_to_vpce" {
  security_group_id            = aws_security_group.rotation.id
  referenced_security_group_id = aws_security_group.vpce.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "Rotation function calls Secrets Manager"
}

############################################################################
# vpce-sg
############################################################################
resource "aws_vpc_security_group_ingress_rule" "vpce_from_app" {
  security_group_id            = aws_security_group.vpce.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "HTTPS from the application tier"
}

resource "aws_vpc_security_group_ingress_rule" "vpce_from_rotation" {
  security_group_id            = aws_security_group.vpce.id
  referenced_security_group_id = aws_security_group.rotation.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "HTTPS from the rotation function"
}
