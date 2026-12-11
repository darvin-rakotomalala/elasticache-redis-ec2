###########################################
## NACLs OUTPUTS
###########################################

output "network_acl_ids" {
  description = "Map of network ACL IDs by tier (public, app, data, cache)."
  value       = { for tier, nacl in aws_network_acl.tier : tier => nacl.id }
}

output "network_acl_arns" {
  description = "Map of network ACL ARNs by tier (public, app, data, cache)."
  value       = { for tier, nacl in aws_network_acl.tier : tier => nacl.arn }
}

output "public_network_acl_id" {
  description = "ID of the public tier network ACL."
  value       = aws_network_acl.tier["public"].id
}

output "app_network_acl_id" {
  description = "ID of the app tier network ACL."
  value       = aws_network_acl.tier["app"].id
}

output "data_network_acl_id" {
  description = "ID of the data tier network ACL."
  value       = aws_network_acl.tier["data"].id
}

output "cache_network_acl_id" {
  description = "ID of the cache tier network ACL."
  value       = aws_network_acl.tier["cache"].id
}

output "network_acl_rule_count" {
  description = "Number of NACL rule entries managed per tier (one per rule and CIDR)."
  value = {
    for tier in keys(local.tiers) :
    tier => length([for r in values(local.nacl_rules) : r if r.tier == tier])
  }
}
