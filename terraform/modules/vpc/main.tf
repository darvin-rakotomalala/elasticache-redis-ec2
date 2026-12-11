###########################################
## VPC
###########################################

locals {
  name = var.naming_prefix
  azs  = slice(var.data_azs_name, 0, 3)

  # Third-octet base per tier: public 1-3, app 11-13, data 21-23, cache 31-33
  tiers = {
    public = 1
    app    = 11
    data   = 21
    cache  = 31
  }

  subnets = {
    for pair in setproduct(keys(local.tiers), range(3)) :
    "${pair[0]}-${pair[1]}" => { tier = pair[0], index = pair[1] }
  }

  # CIDR list per tier, computed from the plan (no resource references -> usable in NACLs / policies)
  tier_cidrs = {
    for tier, base in local.tiers :
    tier => [for i in range(3) : cidrsubnet(var.vpc_cidr, 8, base + i)]
  }
}

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-vpc"
  })
}

# Close the default security group: nothing should ever be attached to it implicitly.
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-default-deny"
  })
}

resource "aws_subnet" "tier" {
  for_each = local.subnets

  vpc_id                  = aws_vpc.main.id
  availability_zone       = local.azs[each.value.index]
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, local.tiers[each.value.tier] + each.value.index)
  map_public_ip_on_launch = each.value.tier == "public"

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-${each.value.tier}-${local.azs[each.value.index]}"
    Tier = each.value.tier
  })
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-igw"
  })
}

# One NAT Gateway (and Elastic IP) per AZ; a single one when var.single_nat_gateway = true
locals {
  nat_indexes = var.single_nat_gateway ? tomap({ "0" = 0 }) : tomap({ "0" = 0, "1" = 1, "2" = 2 })
  az_indexes  = tomap({ "0" = 0, "1" = 1, "2" = 2 })
}

resource "aws_eip" "nat" {
  for_each = local.nat_indexes

  domain = "vpc"

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-nat-${local.azs[each.value]}"
  })

  depends_on = [aws_internet_gateway.main]
}

resource "aws_nat_gateway" "main" {
  for_each = local.nat_indexes

  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.tier["public-${each.value}"].id

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}--nat-${local.azs[each.value]}"
  })
  depends_on = [aws_internet_gateway.main]
}

############################################################################
# Route tables
############################################################################
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-public"
  })
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route_table_association" "public" {
  for_each = local.az_indexes

  subnet_id      = aws_subnet.tier["public-${each.value}"].id
  route_table_id = aws_route_table.public.id
}

# One app route table per AZ -> NAT Gateway of the same AZ (the S3 route is added by the gateway endpoint)
resource "aws_route_table" "app" {
  for_each = local.az_indexes

  vpc_id = aws_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-app-${local.azs[each.value]}"
  })
}

resource "aws_route" "app_nat" {
  for_each = local.az_indexes

  route_table_id         = aws_route_table.app[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.main[var.single_nat_gateway ? "0" : each.key].id
}

resource "aws_route_table_association" "app" {
  for_each = local.az_indexes

  subnet_id      = aws_subnet.tier["app-${each.value}"].id
  route_table_id = aws_route_table.app[each.key].id
}

# Cache and data tiers: local route only, no internet path
resource "aws_route_table" "cache" {
  vpc_id = aws_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-cache"
  })
}

resource "aws_route_table_association" "cache" {
  for_each = local.az_indexes

  subnet_id      = aws_subnet.tier["cache-${each.value}"].id
  route_table_id = aws_route_table.cache.id
}

resource "aws_route_table" "data" {
  vpc_id = aws_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-data"
  })
}

resource "aws_route_table_association" "data" {
  for_each = local.az_indexes

  subnet_id      = aws_subnet.tier["data-${each.value}"].id
  route_table_id = aws_route_table.data.id
}

############################################################################
# Subnet groups
############################################################################
resource "aws_elasticache_subnet_group" "this" {
  name        = "${var.naming_prefix}-redis"
  description = "Private cache subnets for ${var.naming_prefix}"
  subnet_ids  = [for key, subnet in aws_subnet.tier : subnet.id if startswith(key, "cache-")]
}

resource "aws_db_subnet_group" "aurora" {
  name        = "${var.naming_prefix}-aurora"
  description = "Private data subnets for ${var.naming_prefix}"
  subnet_ids  = [for key, subnet in aws_subnet.tier : subnet.id if startswith(key, "data-")]
}

############################################################################
# VPC flow logs (kept from the previous module: enable_flow_log = true)
############################################################################
data "aws_iam_policy_document" "flow_log_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.current_account_id]
    }
  }
}

data "aws_iam_policy_document" "flow_log" {
  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = ["${var.cloudwatch_log_group_flow_arn}:*"]
  }
}

resource "aws_iam_role" "flow_log" {
  name               = "${var.naming_prefix}-vpc-flow-log"
  assume_role_policy = data.aws_iam_policy_document.flow_log_assume.json
}

resource "aws_iam_role_policy" "flow_log" {
  name   = "${var.naming_prefix}-write-flow-logs"
  role   = aws_iam_role.flow_log.id
  policy = data.aws_iam_policy_document.flow_log.json
}

resource "aws_flow_log" "main" {
  vpc_id               = aws_vpc.main.id
  traffic_type         = "ALL"
  log_destination_type = "cloud-watch-logs"
  log_destination      = var.cloudwatch_log_group_flow_arn
  iam_role_arn         = aws_iam_role.flow_log.arn
}
