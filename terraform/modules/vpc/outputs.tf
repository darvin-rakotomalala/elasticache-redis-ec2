###########################################
## VPC OUTPUTS
###########################################

output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.main.id
}

output "vpc_arn" {
  description = "ARN of the VPC."
  value       = aws_vpc.main.arn
}

output "vpc_cidr_block" {
  description = "Primary CIDR block of the VPC."
  value       = aws_vpc.main.cidr_block
}

output "default_security_group_id" {
  description = "ID of the VPC default security group (all rules removed)."
  value       = aws_default_security_group.default.id
}

output "azs" {
  description = "Availability Zones used by the subnets, in index order."
  value       = local.azs
}

# --- Subnets (ordered by AZ index) ------------------------------------------
output "public_subnet_ids" {
  description = "IDs of the public subnets."
  value       = [for i in range(3) : aws_subnet.tier["public-${i}"].id]
}

output "app_subnet_ids" {
  description = "IDs of the app (private, NAT egress) subnets."
  value       = [for i in range(3) : aws_subnet.tier["app-${i}"].id]
}

output "data_subnet_ids" {
  description = "IDs of the data (isolated) subnets."
  value       = [for i in range(3) : aws_subnet.tier["data-${i}"].id]
}

output "cache_subnet_ids" {
  description = "IDs of the cache (isolated) subnets."
  value       = [for i in range(3) : aws_subnet.tier["cache-${i}"].id]
}

output "subnet_cidrs_by_tier" {
  description = "CIDR blocks per tier, ordered by AZ index."
  value       = local.tier_cidrs
}

output "subnet_ids_by_tier" {
  description = "Subnet IDs grouped by tier, ordered by AZ index."
  value = {
    for tier in keys(local.tiers) :
    tier => [for i in range(3) : aws_subnet.tier["${tier}-${i}"].id]
  }
}

# --- Gateways ---------------------------------------------------------------
output "internet_gateway_id" {
  description = "ID of the Internet Gateway."
  value       = aws_internet_gateway.main.id
}

output "nat_gateway_ids" {
  description = "IDs of the NAT Gateways (one per AZ, or one if single_nat_gateway = true)."
  value       = [for k in sort(keys(aws_nat_gateway.main)) : aws_nat_gateway.main[k].id]
}

output "nat_public_ips" {
  description = "Elastic IPs of the NAT Gateways (useful for allow-listing egress traffic)."
  value       = [for k in sort(keys(aws_eip.nat)) : aws_eip.nat[k].public_ip]
}

output "app_nat_route_ids" {
  description = "IDs des routes NAT 0.0.0.0/0 pour les tables de routage app par index AZ."
  value = {
    for k, route in aws_route.app_nat : k => route.id
  }
}

# --- Route tables -----------------------------------------------------------
output "public_route_table_id" {
  description = "ID of the public route table."
  value       = aws_route_table.public.id
}

output "app_route_table_ids" {
  description = "IDs of the per-AZ app route tables, ordered by AZ index."
  value       = [for k in sort(keys(aws_route_table.app)) : aws_route_table.app[k].id]
}

output "cache_route_table_id" {
  description = "ID of the cache route table."
  value       = aws_route_table.cache.id
}

output "data_route_table_id" {
  description = "ID of the data route table."
  value       = aws_route_table.data.id
}

output "private_route_table_ids" {
  description = "All non-public route tables (app, cache, data), e.g. for S3/DynamoDB gateway endpoints."
  value = concat(
    [for k in sort(keys(aws_route_table.app)) : aws_route_table.app[k].id],
    [aws_route_table.cache.id],
    [aws_route_table.data.id],
  )
}

# --- Subnet groups ----------------------------------------------------------
output "elasticache_subnet_group_name" {
  description = "Name of the ElastiCache subnet group."
  value       = aws_elasticache_subnet_group.this.name
}

output "db_subnet_group_name" {
  description = "Name of the Aurora/RDS DB subnet group."
  value       = aws_db_subnet_group.aurora.name
}

# --- Flow logs --------------------------------------------------------------
output "flow_log_id" {
  description = "ID of the VPC flow log."
  value       = aws_flow_log.main.id
}

output "flow_log_role_arn" {
  description = "ARN of the IAM role used by VPC flow logs."
  value       = aws_iam_role.flow_log.arn
}
