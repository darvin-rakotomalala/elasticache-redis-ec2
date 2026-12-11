###########################################
## NACLs
###########################################

locals {
  # Third-octet base per tier: public 1-3, app 11-13, data 21-23, cache 31-33
  tiers = {
    public = 1
    app    = 11
    data   = 21
    cache  = 31
  }

  # CIDR list per tier, computed from the plan (no resource references -> usable in NACLs / policies)
  tier_cidrs = {
    for tier, base in local.tiers :
    tier => [for i in range(3) : cidrsubnet(var.vpc_cidr, 8, base + i)]
  }
}

# Network ACLs: stateless defence in depth. Security groups remain the primary control.
locals {
  all_cidr = ["0.0.0.0/0"]
  eph_from = 1024
  eph_to   = 65535
  nacl_specs = {
    public = [
      { egress = false, from = 80, to = 80, cidrs = local.all_cidr },
      { egress = false, from = 443, to = 443, cidrs = local.all_cidr },
      { egress = false, from = local.eph_from, to = local.eph_to, cidrs = local.all_cidr },
      { egress = true, from = local.eph_from, to = local.eph_to, cidrs = local.all_cidr },
      { egress = true, from = 80, to = 80, cidrs = local.all_cidr },
      { egress = true, from = 443, to = 443, cidrs = local.all_cidr },
      { egress = true, from = var.app_port, to = var.app_port, cidrs = local.tier_cidrs.app },
    ]
    app = [
      { egress = false, from = var.app_port, to = var.app_port, cidrs = local.tier_cidrs.public },
      { egress = false, from = 443, to = 443, cidrs = local.tier_cidrs.app },
      { egress = false, from = local.eph_from, to = local.eph_to, cidrs = local.all_cidr },
      { egress = true, from = 6379, to = 6379, cidrs = local.tier_cidrs.cache },
      { egress = true, from = 5432, to = 5432, cidrs = local.tier_cidrs.data },
      { egress = true, from = 443, to = 443, cidrs = local.all_cidr },
      { egress = true, from = local.eph_from, to = local.eph_to, cidrs = [var.vpc_cidr] },
    ]
    cache = [
      { egress = false, from = 6379, to = 6379, cidrs = local.tier_cidrs.app },
      { egress = false, from = 0, to = 65535, cidrs = local.tier_cidrs.cache },
      { egress = true, from = local.eph_from, to = local.eph_to, cidrs = local.tier_cidrs.app },
      { egress = true, from = 0, to = 65535, cidrs = local.tier_cidrs.cache },
    ]
    data = [
      { egress = false, from = 5432, to = 5432, cidrs = local.tier_cidrs.app },
      { egress = true, from = local.eph_from, to = local.eph_to, cidrs = local.tier_cidrs.app },
    ]
  }

  # Flatten to one entry per (tier, rule, cidr). Rule numbers are unique per tier+direction.
  nacl_rules = {
    for r in flatten([
      for tier, specs in local.nacl_specs : [
        for si, spec in specs : [
          for ci, cidr in spec.cidrs : {
            key    = "${tier}-${spec.egress ? "out" : "in"}-${si}-${ci}"
            tier   = tier
            egress = spec.egress
            number = 100 + (si * 10) + ci
            from   = spec.from
            to     = spec.to
            cidr   = cidr
          }
        ]
      ]
    ]) : r.key => r
  }
}

resource "aws_network_acl" "tier" {
  for_each = local.tiers

  vpc_id     = var.vpc_id
  subnet_ids = [for key, subnet in var.app_subnet_ids : subnet.id if startswith(key, "${each.key}-")]

  tags = merge(var.common_tags, {
    Name = "${var.naming_prefix}-${each.key}"
  })
}

resource "aws_network_acl_rule" "tier" {
  for_each = local.nacl_rules

  network_acl_id = aws_network_acl.tier[each.value.tier].id
  rule_number    = each.value.number
  egress         = each.value.egress
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = each.value.cidr
  from_port      = each.value.from
  to_port        = each.value.to
}
