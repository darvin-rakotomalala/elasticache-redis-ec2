# Technical Specification: Amazon ElastiCache for Redis Cluster, EC2 Application Tier, ALB and Aurora PostgreSQL (Terraform)

|                   |                                                                                                                                                                                        |
|-------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Project**       | Provision an Application Load Balancer, EC2 application tier, Amazon ElastiCache for Redis cluster, Aurora PostgreSQL cluster and S3 artifact bucket, with monitoring, using Terraform |
| **Last updated**  | 2026-11-18                                                                                                                                                                             |
| **Target region** | `us-east-1` (three Availability Zones)                                                                                                                                                 |
| **Tooling**       | Terraform, GitHub Actions (OIDC), AWS Systems Manager Session Manager                                                                                                                  |

---

## 1. Introduction

### 1.1 Purpose

This document specifies how to provision, secure, monitor and validate an **Amazon ElastiCache for Redis** cluster,
together with **Amazon EC2** instances that read from and write to it, entirely as code with **Terraform**.

Amazon ElastiCache is a fully managed, in-memory data store service from AWS that improves application performance and
scalability by serving data from memory instead of from a slower backing store. This project uses the **Redis** engine
in **cluster mode** and demonstrates connecting to it from Python and Java applications running on EC2.

The solution is a complete three-tier stack: an internet-facing **Application Load Balancer (ALB)** in front of the
**EC2 application tier**, an **ElastiCache for Redis** cache tier and an **Aurora PostgreSQL** data tier (cache-aside
pattern), plus an **S3** bucket that holds the application artifact. All of these tiers, and the **monitoring** that
covers them, are core parts of this specification.

### 1.2 Objectives

| #  | Objective                                                                                                       | Success measure                                                                                                                                                              |
|----|-----------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| O1 | Provision a highly available, encrypted ElastiCache for Redis cluster in private subnets                        | Cluster is Multi-AZ with automatic failover; encryption at rest and in transit enabled                                                                                       |
| O2 | Deploy EC2 instances in the same VPC that **write to** and **read from** the cluster                            | A writer instance stores a key and a reader instance retrieves it over TLS                                                                                                   |
| O3 | Keep all access private and least-privilege                                                                     | No public IPs on cache or app tiers; no SSH; Redis reachable only from the application security group                                                                        |
| O4 | Manage everything with Terraform and a reviewed CI/CD pipeline                                                  | `terraform plan` is clean after apply; changes ship through pull requests                                                                                                    |
| O5 | Make the whole stack observable                                                                                 | Redis, application and Aurora logs in CloudWatch; alarms on Redis, Aurora and ALB health, delivered through SNS                                                              |
| O6 | Serve traffic through an ALB, persist data in Aurora PostgreSQL and distribute the application artifact from S3 | An HTTPS request through the ALB reaches healthy targets; a cache miss is served from Aurora and cached in Redis; the JAR is downloaded from S3 through the gateway endpoint |

### 1.3 Scope

| In scope                                                                                                              | Out of scope                                                                                        |
|-----------------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------|
| VPC, subnets, route tables, NAT, NACLs, VPC endpoints                                                                 | Application business logic                                                                          |
| ElastiCache for Redis replication group (cluster mode enabled)                                                        | Redis data modelling, key design and eviction tuning                                                |
| EC2 application tier, IAM instance role, sample Python/Java client                                                    | Production-grade auto scaling of the application tier                                               |
| Application Load Balancer, listeners, target group and health checks                                                  | Domain registration, Route 53 records and ACM certificate issuance                                  |
| Aurora PostgreSQL cluster (writer plus readers), DB subnet group, credentials in Secrets Manager with 30-day rotation | Database schema design, migrations and query tuning                                                 |
| S3 artifact bucket and S3 gateway endpoint                                                                            | Cross-region replication / disaster recovery (ElastiCache Global Datastore, Aurora Global Database) |
| KMS, Secrets Manager (AUTH token and database credentials), SSM Parameter Store                                       |                                                                                                     |
| CloudWatch logs (Redis, application, Aurora), alarms (Redis, Aurora, ALB), SNS notifications                          |                                                                                                     |
| GitHub Actions pipeline using OIDC to assume an AWS role                                                              |                                                                                                     |

> The ALB, Aurora and S3 tiers shown in the architecture diagram are **core components**, not an optional extension.
> The application reads from Redis first and falls back to Aurora on a cache miss (cache-aside pattern).

### 1.4 Assumptions and prerequisites

- An AWS account with permissions to create the resources listed in this document.
- Terraform `>= 1.10` and an AWS provider version pinned to a tested release (for example `~> 6.0`).
- An S3 bucket (encrypted, versioned) for Terraform remote state, created once outside this project.
- A GitHub repository connected to AWS through an IAM OIDC identity provider.
- Applications use a **cluster-aware** Redis client (the cluster runs with cluster mode enabled).
- A validated public **ACM certificate** exists in the target region for the ALB HTTPS listener (its ARN is an input).
- **AWS CloudTrail** is enabled at the account level for API audit logging.

---

## 2. Architecture

### 2.1 Architecture diagram

![ElastiCache for Redis and EC2 architecture](./elasticache-redis-ec2.png)

*Figure 1: Three-AZ VPC with public (ALB, NAT), application, cache and data (Aurora) tiers, S3, supporting AWS services,
and the GitHub Actions to AWS delivery pipeline.*

### 2.2 Components

| Layer              | Component                                                                                              | Purpose                                                                                            |
|--------------------|--------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------|
| **Network**        | VPC `10.0.0.0/16` across 3 AZs                                                                         | Isolated network for all tiers                                                                     |
|                    | Public subnets + Internet Gateway                                                                      | Host the ALB and the NAT Gateways                                                                  |
|                    | 3 NAT Gateways (one per AZ)                                                                            | Outbound-only internet for the application tier (package installation)                             |
|                    | Private app subnets                                                                                    | EC2 application instances; no public IPs                                                           |
|                    | Private cache subnets + ElastiCache subnet group                                                       | Place Redis nodes with no internet route                                                           |
|                    | Private data subnets + DB subnet group                                                                 | Place the Aurora cluster with no internet route                                                    |
| **Load balancing** | Application Load Balancer (internet-facing), listeners 80 and 443, target group                        | TLS termination, HTTP to HTTPS redirect and health-checked traffic distribution                    |
| **Compute**        | 2 EC2 instances (Amazon Linux 2023)                                                                    | Application tier; one writer client and one reader client for Redis                                |
| **Cache**          | ElastiCache replication group                                                                          | Redis cluster: 3 shards x (1 primary + 2 replicas), Multi-AZ, automatic failover                   |
| **Data**           | Aurora PostgreSQL cluster (1 writer + 2 readers, one per AZ)                                           | System of record; read on cache misses                                                             |
| **Storage**        | S3 artifact bucket                                                                                     | Holds the Spring Boot application JAR                                                              |
| **Security**       | Security groups: `alb-sg`, `ec2-app-sg`, `redis-sg`, `aurora-sg`, `rotation-sg`, `vpce-sg`             | Stateful, security-group-to-security-group access control                                          |
|                    | Network ACLs                                                                                           | Additional stateless layer per subnet tier                                                         |
|                    | KMS customer-managed key                                                                               | Encrypts cache data, Aurora storage, CloudWatch log groups and secrets                             |
|                    | Secrets Manager secrets                                                                                | Redis AUTH token and the Aurora master credentials (generated by Terraform, rotated every 30 days) |
|                    | IAM role and instance profile                                                                          | Least-privilege access for the EC2 instances                                                       |
| **Platform**       | VPC endpoints: SSM, SSM Messages, EC2 Messages, Secrets Manager, CloudWatch Logs; S3 gateway endpoint  | Private connectivity to AWS APIs and S3                                                            |
|                    | SSM Parameter Store                                                                                    | Publishes the Redis and database endpoints to applications                                         |
|                    | AWS Systems Manager Session Manager                                                                    | Shell access and database port forwarding with no bastion host and no SSH                          |
| **Observability**  | CloudWatch log groups (Redis, application, Aurora), alarms (Redis, Aurora, ALB), SNS topic, CloudTrail | Logs, enhanced monitoring, health alerts and notifications, API audit                              |
| **Delivery**       | GitHub, GitHub Actions, IAM OIDC provider                                                              | Plan and apply Terraform without long-lived AWS keys                                               |

### 2.3 Traffic and operational flows

**Request flow (data plane)**

1. A user sends an HTTPS request (TLS 1.2/1.3) to the **ALB**. Port 80 is redirected to 443. The ALB forwards the
   request
   to a healthy EC2 instance in the application tier.
2. The application reads the Redis endpoint and port from **SSM Parameter Store**, and the AUTH token from **Secrets
   Manager**.
3. The application connects to the Redis **configuration endpoint** on TCP **6379** over **TLS** and authenticates with
   the AUTH token. A cluster-aware client discovers the shard topology and routes each key to the right primary (writes)
   or replica (reads).
4. On a cache miss the application reads from **Aurora** over the private network (TCP 5432, TLS) using the credentials
   in Secrets Manager, populates Redis (cache-aside pattern) and returns the response through the ALB to the user.

**Deployment artifact flow**

- An EC2 instance downloads the application JAR from the **S3** artifact bucket through the S3 gateway endpoint, using
  the read-only permission of its instance profile.

**Administration flow**

- Operators open a shell on the instances with **Session Manager** through the SSM interface endpoints. Database
  administration uses SSM **port forwarding** to the Aurora writer endpoint. There is no bastion host, no inbound SSH
  rule and no public IP.

**Provisioning flow**

- Code is pushed to GitHub, GitHub Actions authenticates to AWS with **OIDC** (short-lived credentials), runs
  `terraform plan` on pull requests and `terraform apply` on merge.

**Observability flow**

- Redis `slow-log` and `engine-log`, application logs and Aurora PostgreSQL logs are delivered to CloudWatch Logs (all
  encrypted with KMS). Metrics from Redis, Aurora and the ALB feed CloudWatch alarms that publish to SNS. API activity
  is
  audited by CloudTrail.

### 2.4 Key design decisions

| Topic           | Decision                                                                                                            | Rationale                                                                                                                                                        |
|-----------------|---------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Cluster mode    | **Enabled**: 3 shards, 2 replicas per shard (9 nodes)                                                               | Horizontal write scaling and fault tolerance                                                                                                                     |
| Availability    | Multi-AZ with automatic failover                                                                                    | Survive a node or AZ failure                                                                                                                                     |
| Engine          | Redis OSS `7.1`, parameter group family `redis7`                                                                    | Latest Redis OSS version supported by ElastiCache; Valkey is available as an alternative engine (see [Section 14](#14-risks-open-items-and-diagram-corrections)) |
| Node type       | Current generation Graviton: `cache.t4g.small` (dev), `cache.r7g.large` (prod)                                      | Previous-generation types such as `cache.t2.*` should not be used                                                                                                |
| Parameter group | Custom group, `cluster-enabled = yes`                                                                               | Explicit, reviewable configuration                                                                                                                               |
| Encryption      | At rest with a KMS customer-managed key; in transit with TLS                                                        | Protect data on disk and on the wire                                                                                                                             |
| Authentication  | AUTH token generated by Terraform and stored in Secrets Manager                                                     | No credentials in code or variables                                                                                                                              |
| Network access  | Private subnets only; security-group-to-security-group rules                                                        | No CIDR-based exposure of Redis                                                                                                                                  |
| Instance access | SSM Session Manager only                                                                                            | No bastion, no SSH keys, auditable sessions                                                                                                                      |
| VPC CIDR        | `10.0.0.0/16` (configurable)                                                                                        | Room for four tiers across three AZs                                                                                                                             |
| NAT Gateways    | One per AZ in production; a single NAT is acceptable in dev                                                         | AZ-independent egress versus cost                                                                                                                                |
| Load balancer   | Internet-facing ALB in the three public subnets; HTTP redirects to HTTPS, TLS 1.2/1.3                               | Single public entry point; the application tier stays private                                                                                                    |
| Database        | Aurora PostgreSQL: 1 writer + 2 readers across 3 AZs, in isolated data subnets                                      | Durable system of record behind the cache; automatic failover                                                                                                    |
| DB credentials  | Random master password stored in a KMS-encrypted Secrets Manager secret, rotated every 30 days by a rotation Lambda | No password in code or variables; applications read it from Secrets Manager at connect time                                                                      |
| Artifact store  | Private S3 bucket reached through a gateway endpoint with an endpoint policy                                        | Application JAR never crosses the internet                                                                                                                       |
| Monitoring      | CloudWatch logs and alarms for Redis, application, Aurora and ALB, notified through SNS                             | One alerting path for every tier                                                                                                                                 |

---

## 3. Network Design

### 3.1 VPC and subnet plan

**VPC:** `10.0.0.0/16`, DNS hostnames enabled, DNS support enabled.

| Tier            | Purpose               | AZ-a (`us-east-1a`) | AZ-b (`us-east-1b`) | AZ-c (`us-east-1c`) | Internet path                           |
|-----------------|-----------------------|---------------------|---------------------|---------------------|-----------------------------------------|
| **Public**      | NAT Gateways, ALB     | `10.0.1.0/24`       | `10.0.2.0/24`       | `10.0.3.0/24`       | Internet Gateway (inbound and outbound) |
| **Application** | EC2 instances         | `10.0.11.0/24`      | `10.0.12.0/24`      | `10.0.13.0/24`      | Outbound only, via NAT Gateway          |
| **Data**        | Aurora PostgreSQL     | `10.0.21.0/24`      | `10.0.22.0/24`      | `10.0.23.0/24`      | None                                    |
| **Cache**       | ElastiCache for Redis | `10.0.31.0/24`      | `10.0.32.0/24`      | `10.0.33.0/24`      | None                                    |

Design rules:

- Only the public subnets auto-assign public IPs.
- The cache and data tiers have **no route to the internet** (no Internet Gateway route, no NAT route).
- The application tier uses the NAT Gateway in its **own AZ** so that an AZ failure does not break egress for the other
  AZs.
- The EC2 instances need outbound access only to install the Python and Java client libraries. Removing this need (by
  baking a custom AMI) would allow the NAT Gateways to be dropped entirely.

### 3.2 Route tables

| Route table             | Associated subnets            | Routes                                                                                                        |
|-------------------------|-------------------------------|---------------------------------------------------------------------------------------------------------------|
| `public`                | 3 public subnets              | `10.0.0.0/16` local; `0.0.0.0/0` to Internet Gateway                                                          |
| `app-<az>` (one per AZ) | Application subnet of that AZ | `10.0.0.0/16` local; `0.0.0.0/0` to the NAT Gateway of the same AZ; S3 prefix list to the S3 gateway endpoint |
| `cache`                 | 3 cache subnets               | `10.0.0.0/16` local only                                                                                      |
| `data`                  | 3 data subnets                | `10.0.0.0/16` local only                                                                                      |

> The application tier reaches the internet only through NAT.

### 3.3 Terraform sketch

Subnets are generated from a tier map so that the CIDR plan above stays in one place:

```hcl
data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 3)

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
}

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.name}-vpc" }
}

resource "aws_subnet" "tier" {
  for_each = local.subnets

  vpc_id                  = aws_vpc.main.id
  availability_zone       = local.azs[each.value.index]
  cidr_block = cidrsubnet(var.vpc_cidr, 8, local.tiers[each.value.tier] + each.value.index)
  map_public_ip_on_launch = each.value.tier == "public"

  tags = {
    Name = "${var.name}-${each.value.tier}-${local.azs[each.value.index]}"
    Tier = each.value.tier
  }
}

resource "aws_elasticache_subnet_group" "this" {
  name        = "${var.name}-redis"
  description = "Private cache subnets for ${var.name}"
  subnet_ids  = [for key, subnet in aws_subnet.tier : subnet.id if startswith(key, "cache-")]
}
```

The Internet Gateway, one Elastic IP and NAT Gateway per AZ, and the route tables in section 3.2 follow the same
pattern.

**Outputs:** VPC ID, subnet IDs per tier, ElastiCache subnet group name, route table IDs.

---

## 4. Security Design

Security is applied in layers: security groups (stateful, primary control), network ACLs (stateless, defence in depth),
private connectivity through VPC endpoints, encryption everywhere, and least-privilege IAM.

### 4.1 Security groups

Create the groups with `aws_security_group` and manage every rule as a separate `aws_vpc_security_group_ingress_rule` /
`aws_vpc_security_group_egress_rule` resource. Inline rules cause circular dependencies between groups that reference
each other. Reference **security groups, not IP addresses**, wherever possible, and give every rule a description.

| Security group | Direction | Protocol / port                 | Peer                                                             | Description                                                            |
|----------------|-----------|---------------------------------|------------------------------------------------------------------|------------------------------------------------------------------------|
| `ec2-app-sg`   | Ingress   | *none for SSH*                  | n/a                                                              | Access is through SSM only                                             |
|                | Ingress   | TCP app port (for example 8080) | `alb-sg`                                                         | Application traffic from the load balancer                             |
|                | Egress    | TCP 6379                        | `redis-sg`                                                       | Redis from application                                                 |
|                | Egress    | TCP 443                         | `vpce-sg`                                                        | AWS APIs through VPC endpoints                                         |
|                | Egress    | TCP 443                         | `0.0.0.0/0`                                                      | Package installation through NAT (remove if using a baked AMI)         |
|                | Egress    | TCP 5432                        | `aurora-sg`                                                      | PostgreSQL                                                             |
| **`redis-sg`** | Ingress   | TCP 6379                        | `ec2-app-sg` (and any group in `var.allowed_security_group_ids`) | Redis from application                                                 |
|                | Egress    | *none*                          | n/a                                                              | Redis nodes need no outbound access                                    |
| `vpce-sg`      | Ingress   | TCP 443                         | `ec2-app-sg`, `rotation-sg`                                      | HTTPS from the application tier to interface endpoints                 |
| `alb-sg`       | Ingress   | TCP 80, 443                     | `0.0.0.0/0`                                                      | Public HTTP (redirect to HTTPS) and HTTPS                              |
|                | Egress    | TCP app port                    | `ec2-app-sg`                                                     | Forward to application tier                                            |
| `aurora-sg`    | Ingress   | TCP 5432                        | `ec2-app-sg`, `rotation-sg`                                      | PostgreSQL from the application and the rotation function              |
|                | Egress    | *none*                          | n/a                                                              | Aurora needs no outbound access                                        |
| `rotation-sg`  | Egress    | TCP 5432                        | `aurora-sg`                                                      | Rotation function connects to Aurora                                   |
|                | Egress    | TCP 443                         | `vpce-sg`                                                        | Rotation function calls Secrets Manager through the interface endpoint |
|                | Ingress   | *none*                          | n/a                                                              | The function is invoked by Secrets Manager, not over the network       |

> **Correction to the original draft:** `redis-sg` ingress on 6379 **only from the application security group**, never
> from `0.0.0.0/0`. The draft's `public-facing-sg` was also renamed `alb-sg` to match the diagram, and its "allow all
> egress" rule was narrowed.

```hcl
resource "aws_security_group" "redis" {
  name_prefix = "${var.name}-redis-"
  description = "ElastiCache for Redis cluster"
  vpc_id      = aws_vpc.main.id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "redis_from_app" {
  security_group_id            = aws_security_group.redis.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 6379
  to_port                      = 6379
  description                  = "Redis from application"
}

resource "aws_vpc_security_group_egress_rule" "app_to_redis" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.redis.id
  ip_protocol                  = "tcp"
  from_port                    = 6379
  to_port                      = 6379
  description                  = "Redis from application"
}
```

**Outputs:** security group IDs.

### 4.2 Network ACLs (additional layer)

NACLs are stateless, so return traffic (ephemeral ports `1024-65535`) must be allowed explicitly.

| Subnet tier | Inbound                                                                                  | Outbound                                                                                  |
|-------------|------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------|
| Public      | TCP 80, 443 from `0.0.0.0/0`; ephemeral from `0.0.0.0/0`                                 | Ephemeral to `0.0.0.0/0`; TCP 80, 443 to `0.0.0.0/0`; TCP app port to application subnets |
| Application | App port from public subnets (ALB); ephemeral return traffic from `0.0.0.0/0`            | TCP 6379 to cache subnets; TCP 5432 to data subnets; TCP 443 to VPC CIDR and `0.0.0.0/0`  |
| Cache       | TCP 6379 from application subnets; all TCP from cache subnets (node-to-node replication) | Ephemeral to application subnets; all TCP to cache subnets                                |
| Data        | TCP 5432 from application subnets                                                        | Ephemeral to application subnets                                                          |

Notes: the cache tier must also allow traffic between its own subnets so that replication and cluster communication keep
working. Validate the NACLs in a dev environment before production, because an over-strict rule can silently break
failover.

> The original draft used port `5432` (PostgreSQL) in the generic NACL rules and had no rule for Redis `6379`; this has
> been corrected.

### 4.3 VPC endpoints

| Endpoint                                | Type      | Why                                                                      |
|-----------------------------------------|-----------|--------------------------------------------------------------------------|
| `com.amazonaws.<region>.ssm`            | Interface | Systems Manager API calls                                                |
| `com.amazonaws.<region>.ssmmessages`    | Interface | Session Manager connections                                              |
| `com.amazonaws.<region>.ec2messages`    | Interface | SSM Agent command channel                                                |
| `com.amazonaws.<region>.secretsmanager` | Interface | Read the Redis AUTH token without internet access                        |
| `com.amazonaws.<region>.logs`           | Interface | Application logs to CloudWatch                                           |
| `com.amazonaws.<region>.s3`             | Gateway   | Artifact bucket access (with an endpoint policy restricting the buckets) |

- Interface endpoints use `private_dns_enabled = true`, are placed in the application subnets, and use `vpce-sg`.
- **No ElastiCache endpoint is required for application traffic.** Clients connect straight to the cache nodes inside
  the VPC. An `elasticache` interface endpoint is only needed if instances call the ElastiCache *management* API (for
  example `DescribeReplicationGroups`); the original draft included it by default.
- Because a NAT Gateway exists, the endpoints are a security and cost choice (private traffic, lower NAT data charges),
  not a connectivity requirement.

**Outputs:** endpoint IDs.

### 4.4 Encryption with AWS KMS

One customer-managed key (alias `alias/<name>-redis`) encrypts:

1. ElastiCache data at rest,
2. the Aurora cluster storage, its Performance Insights data and the Aurora credentials secret in Secrets Manager,
3. the CloudWatch log groups (Redis, application and Aurora PostgreSQL logs),
4. the Secrets Manager secret holding the AUTH token.

The key has automatic rotation enabled and a 30-day deletion window. Its policy has two statements:

1. **Default administration**: the account root principal, so access is delegated to IAM policies.
2. **CloudWatch Logs**: the service principal `logs.<region>.amazonaws.com` may use the key, restricted by the
   `kms:EncryptionContext:aws:logs:arn` condition to the log groups of this project.

```hcl
data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "kms" {
  statement {
    sid = "EnableIAMPolicies"
    actions = ["kms:*"]
    resources = ["*"]

    principals {
      type = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }

  statement {
    sid = "AllowCloudWatchLogs"
    actions = [
      "kms:Encrypt*",
      "kms:Decrypt*",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:Describe*",
    ]
    resources = ["*"]

    principals {
      type = "Service"
      identifiers = ["logs.${var.region}.amazonaws.com"]
    }

    condition {
      test     = "ArnLike"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values = [
        "arn:aws:logs:${var.region}:${data.aws_caller_identity.current.account_id}:log-group:/elasticache/${var.name}/*",
        "arn:aws:logs:${var.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/ec2/${var.name}/*",
        "arn:aws:logs:${var.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/rds/cluster/${var.name}-aurora/*",
      ]
    }
  }
}

resource "aws_kms_key" "redis" {
  description             = "Encryption key for ${var.name} Redis, Aurora, logs and secrets"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kms.json
}

resource "aws_kms_alias" "redis" {
  name          = "alias/${var.name}-redis"
  target_key_id = aws_kms_key.redis.key_id
}
```

The identity that runs Terraform (the CI/CD role) also needs `kms:CreateGrant`, `kms:DescribeKey` and `kms:Decrypt` on
this key so that ElastiCache can use it. Splitting this into separate keys per data domain is a valid hardening step if
different teams own the cache and the logs.

**Outputs:** key ARN and alias.

### 4.5 Redis AUTH token and Secrets Manager

ElastiCache requires encryption in transit to be enabled before an AUTH token can be used. The token is generated by
Terraform and never typed by a person:

- Generate with `random_password` (16 to 128 characters). Redis does not accept `@`, `"` or `/`, so restrict
  `override_special`.
- Store it in an `aws_secretsmanager_secret` encrypted with the KMS key above.
- Reference `aws_secretsmanager_secret_version.auth.secret_string` from the replication group.

```hcl
resource "random_password" "auth" {
  length           = 32
  special          = true
  override_special = "!&#$^<>-"
}

resource "aws_secretsmanager_secret" "auth" {
  name       = "${var.environment}/${var.name}/redis/auth-token"
  kms_key_id = aws_kms_key.redis.arn
}

resource "aws_secretsmanager_secret_version" "auth" {
  secret_id     = aws_secretsmanager_secret.auth.id
  secret_string = random_password.auth.result
}
```

Handling notes:

- **Terraform state contains the token.** Encrypt the state bucket, restrict access to it, and never expose the value in
  outputs (output the secret **ARN** only).
- This merges two duplicate sections of the original draft that described the same token.
- To rotate without downtime, use the replication group's `auth_token_update_strategy` (`ROTATE`, then `SET`) in a
  recent AWS provider 5.x/6.x release.
- Hardening option: replace the shared AUTH token with Redis **users and user groups (RBAC)**, which allow
  per-application credentials and permissions.

**Outputs:** secret ARN.

### 4.6 IAM for the EC2 instances

The instance role grants only what the application needs. Redis data access is controlled by the network and the AUTH
token, and Aurora data access by the network and the database credentials, not by IAM.

| Permission                                      | Resource                                                                             | Purpose                                           |
|-------------------------------------------------|--------------------------------------------------------------------------------------|---------------------------------------------------|
| `AmazonSSMManagedInstanceCore` (managed policy) | n/a                                                                                  | Session Manager and SSM Agent                     |
| `ssm:GetParameter`, `ssm:GetParameters`         | The Redis and database parameter ARNs                                                | Read the Redis and database endpoints             |
| `secretsmanager:GetSecretValue`                 | The AUTH token secret ARN and the Aurora credentials secret ARN                      | Read the Redis token and the database credentials |
| `kms:Decrypt`                                   | The KMS key, with condition `kms:ViaService = secretsmanager.<region>.amazonaws.com` | Decrypt the secrets only through Secrets Manager  |
| `logs:CreateLogStream`, `logs:PutLogEvents`     | The application log group ARN                                                        | Ship application logs                             |
| `s3:GetObject`                                  | `arn:aws:s3:::<artifact-bucket>/*`                                                   | Download the application JAR                      |

```hcl
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "app" {
  name               = "${var.name}-app-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.app.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "redis_access" {
  statement {
    sid = "ReadConnectionParameters"
    actions = ["ssm:GetParameter", "ssm:GetParameters"]
    resources = [
      aws_ssm_parameter.redis_endpoint.arn,
      aws_ssm_parameter.redis_port.arn,
      aws_ssm_parameter.db_writer_endpoint.arn,
      aws_ssm_parameter.db_reader_endpoint.arn,
    ]
  }

  statement {
    sid = "ReadAuthToken"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.auth.arn]
  }

  statement {
    sid = "ReadDatabaseCredentials"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.db.arn]
  }

  statement {
    sid = "ReadArtifacts"
    actions = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.artifacts.arn}/*"]
  }

  statement {
    sid = "DecryptSecrets"
    actions = ["kms:Decrypt"]
    resources = [aws_kms_key.redis.arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values = ["secretsmanager.${var.region}.amazonaws.com"]
    }
  }

  statement {
    sid = "WriteAppLogs"
    actions = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.app.arn}:*"]
  }
}

resource "aws_iam_policy" "redis_access" {
  name   = "${var.name}-redis-access"
  policy = data.aws_iam_policy_document.redis_access.json
}

resource "aws_iam_role_policy_attachment" "redis_access" {
  role       = aws_iam_role.app.name
  policy_arn = aws_iam_policy.redis_access.arn
}

resource "aws_iam_instance_profile" "app" {
  name = "${var.name}-app-profile"
  role = aws_iam_role.app.name
}
```

**Outputs:** role ARN, instance profile name.

---

## 5. ElastiCache for Redis Cluster

### 5.1 Building blocks

An ElastiCache for Redis cluster lives inside a VPC, in a **subnet group** (a collection of subnets). It is configured
through:

- a **parameter group** (key-value engine settings),
- a **node type**, a number of **node groups (shards)** and **replicas per shard**,
- a **security group** that allows ingress on the Redis port,
- a **KMS key** (encryption at rest) and an **AUTH token** (client authentication, with TLS in transit),
- optional **log delivery** (slow log and engine log) to CloudWatch Logs.

For high availability the replicas of each shard are spread across Availability Zones.

### 5.2 Configuration summary

| Setting          | Value                                                                                             |
|------------------|---------------------------------------------------------------------------------------------------|
| Resource         | `aws_elasticache_replication_group`                                                               |
| Engine / version | `redis` / `7.1` (variable)                                                                        |
| Cluster mode     | Enabled (`cluster-enabled = yes` in the parameter group)                                          |
| Topology         | `num_node_groups = 3`, `replicas_per_node_group = 2` (9 nodes)                                    |
| Failover         | `automatic_failover_enabled = true`, `multi_az_enabled = true`                                    |
| Port             | `6379`                                                                                            |
| Encryption       | At rest with the KMS key; in transit required (TLS)                                               |
| Authentication   | AUTH token from Secrets Manager                                                                   |
| Backups          | 7-day retention, snapshot window `03:00-04:00`                                                    |
| Maintenance      | `sun:05:00-sun:06:00` (must not overlap the snapshot window), `auto_minor_version_upgrade = true` |
| Logs             | `slow-log` and `engine-log`, JSON, to CloudWatch Logs                                             |

### 5.3 Terraform

```hcl
resource "aws_elasticache_parameter_group" "redis" {
  name        = "${var.name}-redis7-cluster"
  family      = "redis7"
  description = "Cluster-mode-enabled parameter group for ${var.name}"

  parameter {
    name  = "cluster-enabled"
    value = "yes"
  }
}

resource "aws_cloudwatch_log_group" "slow_log" {
  name              = "/elasticache/${var.name}/slow-log"
  retention_in_days = 30
  kms_key_id        = aws_kms_key.redis.arn
}

resource "aws_cloudwatch_log_group" "engine_log" {
  name              = "/elasticache/${var.name}/engine-log"
  retention_in_days = 30
  kms_key_id        = aws_kms_key.redis.arn
}

resource "aws_elasticache_replication_group" "redis" {
  replication_group_id = var.name
  description          = "ElastiCache for Redis for ${var.name}"

  engine               = "redis"
  engine_version       = var.engine_version
  node_type            = var.node_type
  port                 = 6379
  parameter_group_name = aws_elasticache_parameter_group.redis.name
  subnet_group_name    = aws_elasticache_subnet_group.this.name
  security_group_ids = [aws_security_group.redis.id]

  num_node_groups            = var.num_node_groups
  replicas_per_node_group    = var.replicas_per_node_group
  automatic_failover_enabled = true
  multi_az_enabled           = true

  at_rest_encryption_enabled = true
  kms_key_id                 = aws_kms_key.redis.arn
  transit_encryption_enabled = true
  transit_encryption_mode    = "required"
  auth_token                 = aws_secretsmanager_secret_version.auth.secret_string

  snapshot_retention_limit   = 7
  snapshot_window            = "03:00-04:00"
  maintenance_window         = "sun:05:00-sun:06:00"
  auto_minor_version_upgrade = true

  log_delivery_configuration {
    destination      = aws_cloudwatch_log_group.slow_log.name
    destination_type = "cloudwatch-logs"
    log_format       = "json"
    log_type         = "slow-log"
  }

  log_delivery_configuration {
    destination      = aws_cloudwatch_log_group.engine_log.name
    destination_type = "cloudwatch-logs"
    log_format       = "json"
    log_type         = "engine-log"
  }

  tags = local.tags
}
```

For production, consider `lifecycle { prevent_destroy = true }` and a `final_snapshot_identifier`.

### 5.4 Publishing connection details (SSM Parameter Store)

Applications discover the cluster through parameters rather than hard-coded values:

```hcl
resource "aws_ssm_parameter" "redis_endpoint" {
  name  = "/${var.environment}/${var.name}/redis/endpoint"
  type  = "String"
  value = aws_elasticache_replication_group.redis.configuration_endpoint_address
}

resource "aws_ssm_parameter" "redis_port" {
  name = "/${var.environment}/${var.name}/redis/port"
  type = "String"
  value = tostring(aws_elasticache_replication_group.redis.port)
}
```

With cluster mode enabled, clients must use the **configuration endpoint** (`configuration_endpoint_address`), not the
primary endpoint.

### 5.5 Sizing and cost

- 3 shards with 2 replicas each is **9 nodes**; cost scales linearly with nodes and node size.
- Size `node_type`, `num_node_groups` and `replicas_per_node_group` per environment. For development, override the
  defaults in `dev.tfvars` (for example 1 shard with 1 replica) while keeping Multi-AZ and encryption identical to
  production.
- Cluster mode enabled requires cluster-aware clients and limits multi-key operations to keys in the same hash slot.
  Confirm that the target applications accept this before choosing it.

**Outputs:** replication group ID, configuration endpoint address, port.

---

## 6. EC2 Application Tier

### 6.1 Requirements

Two EC2 instances act as Redis clients: a **writer** that stores data in the cluster and a **reader** that retrieves it.

| Setting          | Value                                                                                                                                                |
|------------------|------------------------------------------------------------------------------------------------------------------------------------------------------|
| AMI              | Amazon Linux 2023 (latest, via `aws_ami` data source)                                                                                                |
| Instance type    | `t3.large` (variable)                                                                                                                                |
| Count            | 2 (`writer`, `reader`), placed in **different** application subnets (AZ-a and AZ-b); both are registered in the ALB target group                     |
| Subnet           | Private application subnets                                                                                                                          |
| Public IP        | None                                                                                                                                                 |
| Security group   | `ec2-app-sg`                                                                                                                                         |
| IAM              | Instance profile from section 4.6                                                                                                                    |
| Metadata service | IMDSv2 required (`http_tokens = "required"`)                                                                                                         |
| Storage          | Encrypted gp3 root volume                                                                                                                            |
| Monitoring       | Detailed (1-minute) monitoring enabled                                                                                                               |
| Access           | SSM Session Manager only                                                                                                                             |
| Bootstrap        | `user_data` installs Python 3, the Redis and AWS client libraries and Java 21, exports connection settings and downloads the application JAR from S3 |

### 6.2 Terraform

```hcl
data "aws_ami" "al2023" {
  most_recent = true
  owners = ["amazon"]

  filter {
    name = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

locals {
  app_instances = {
    writer = { subnet_index = 0 }
    reader = { subnet_index = 1 }
  }
}

resource "aws_instance" "app" {
  for_each = local.app_instances

  ami                         = data.aws_ami.al2023.id
  instance_type               = var.app_instance_type
  subnet_id                   = aws_subnet.tier["app-${each.value.subnet_index}"].id
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile        = aws_iam_instance_profile.app.name
  associate_public_ip_address = false
  monitoring                  = true
  user_data_replace_on_change = true

  user_data = templatefile("${path.module}/templates/user_data.sh.tpl", {
    region          = var.region
    environment     = var.environment
    name            = var.name
    secret_arn      = aws_secretsmanager_secret.auth.arn
    db_secret_arn   = aws_secretsmanager_secret.db.arn
    artifact_bucket = aws_s3_bucket.artifacts.bucket
  })

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true
  }

  tags = merge(local.tags, { Name = "${var.name}-${each.key}", Role = each.key })

  lifecycle {
    ignore_changes = [ami] # pin or update the AMI deliberately
  }
}
```

`templates/user_data.sh.tpl`:

```bash
#!/bin/bash
set -euxo pipefail

dnf install -y python3 python3-pip java-21-amazon-corretto-headless

# Isolated Python environment for the sample clients
python3 -m venv /opt/redis-demo/venv
/opt/redis-demo/venv/bin/pip install --upgrade pip redis boto3

# Connection settings for the sample clients
cat > /etc/profile.d/redis-demo.sh <<EOT
export AWS_REGION=${region}
export REDIS_PARAM_PREFIX=/${environment}/${name}/redis
export REDIS_AUTH_SECRET_ARN=${secret_arn}
export DB_PARAM_PREFIX=/${environment}/${name}/db
export DB_SECRET_ARN=${db_secret_arn}
export ARTIFACT_BUCKET=${artifact_bucket}
EOT

# Application artifact from S3 (through the gateway endpoint); tolerate a bucket that has no JAR yet
mkdir -p /opt/app
aws s3 cp "s3://${artifact_bucket}/app/app.jar" /opt/app/app.jar || echo "No application JAR published yet"

# SSM Agent ships with Amazon Linux 2023; make sure it is running
systemctl enable --now amazon-ssm-agent
```

Library notes (corrections to the original draft):

- Use **`redis`** (redis-py 4.1 or later), which includes native cluster support through `redis.cluster.RedisCluster`.
  The `redis-py-cluster` package is no longer maintained.
- Installing `boto3` already installs `botocore`; a separate install is unnecessary.
- For Java use a cluster-aware client such as **Lettuce** or Jedis with JDK 21 (Amazon Corretto).

### 6.3 Sample client: Python

```python
import os

import boto3
from redis.cluster import RedisCluster

region = os.environ["AWS_REGION"]
prefix = os.environ["REDIS_PARAM_PREFIX"]

ssm = boto3.client("ssm", region_name=region)
secrets = boto3.client("secretsmanager", region_name=region)

host = ssm.get_parameter(Name=f"{prefix}/endpoint")["Parameter"]["Value"]
port = int(ssm.get_parameter(Name=f"{prefix}/port")["Parameter"]["Value"])
token = secrets.get_secret_value(SecretId=os.environ["REDIS_AUTH_SECRET_ARN"])["SecretString"]

client = RedisCluster(host=host, port=port, password=token, ssl=True, decode_responses=True)

# Writer instance
client.set("demo:greeting", "hello from the writer", ex=300)

# Reader instance
print(client.get("demo:greeting"))
```

### 6.4 Sample client: Java (Lettuce)

```java
RedisURI uri = RedisURI.builder()
        .withHost(endpoint)
        .withPort(6379)
        .withSsl(true)
        .withPassword(authToken.toCharArray())
        .build();

RedisClusterClient client = RedisClusterClient.create(uri);
client.

setOptions(ClusterClientOptions.builder()
        .

topologyRefreshOptions(ClusterTopologyRefreshOptions.builder()
                .

enablePeriodicRefresh(Duration.ofMinutes(1))
        .

enableAllAdaptiveRefreshTriggers()
                .

build())
        .

build());

        try(
StatefulRedisClusterConnection<String, String> connection = client.connect()){
        connection.

sync().

set("demo:greeting","hello from Java");
    System.out.

println(connection.sync().

get("demo:greeting"));
        }
```

The application reads the Aurora endpoints from the `/<env>/<name>/db/*` parameters and the credentials from the Secrets
Manager
secret (section 9.3), then follows the cache-aside pattern described in section 2.3.

**Outputs:** instance IDs, private IPs and the `aws ssm start-session` command for each instance.

---

## 7. Application Load Balancer

### 7.1 Requirements

The ALB is the single public entry point. It terminates TLS and forwards traffic to the application tier, which stays in
private subnets.

| Setting        | Value                                                                                                        |
|----------------|--------------------------------------------------------------------------------------------------------------|
| Scheme         | Internet-facing, in the three public subnets (one per AZ)                                                    |
| Security group | `alb-sg`: allow TCP 80 and 443 from the internet; egress only to `ec2-app-sg` on the application port        |
| Listener 80    | Redirect to HTTPS (HTTP 301)                                                                                 |
| Listener 443   | ACM certificate (`var.acm_certificate_arn`) and a TLS 1.2/1.3 policy (`ELBSecurityPolicy-TLS13-1-2-2021-06`) |
| Target group   | Protocol HTTP on `var.app_port` (for example 8080), target type `instance`                                   |
| Targets        | Both EC2 application instances, registered through target group attachments                                  |
| Health check   | `var.health_check_path`, success codes `200-399`, 30-second interval, 3 healthy / 3 unhealthy thresholds     |
| Hardening      | `drop_invalid_header_fields = true`; deletion protection in `prod`                                           |

### 7.2 Security group rules

```hcl
resource "aws_security_group" "alb" {
  name_prefix = "${var.name}-alb-"
  description = "Public Application Load Balancer"
  vpc_id      = aws_vpc.main.id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  description       = "HTTP from the internet (redirected to HTTPS)"
}

resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "HTTPS from the internet"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  description                  = "Forward to application tier"
}

resource "aws_vpc_security_group_ingress_rule" "app_from_alb" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  description                  = "Application traffic from the load balancer"
}
```

### 7.3 Terraform

```hcl
resource "aws_lb" "app" {
  name                       = "${var.name}-alb"
  load_balancer_type         = "application"
  internal                   = false
  security_groups = [aws_security_group.alb.id]
  subnets                    = [for key, subnet in aws_subnet.tier : subnet.id if startswith(key, "public-")]
  drop_invalid_header_fields = true
  enable_deletion_protection = var.environment == "prod"

  tags = local.tags
}

resource "aws_lb_target_group" "app" {
  name        = "${var.name}-app"
  port        = var.app_port
  protocol    = "HTTP"
  target_type = "instance"
  vpc_id      = aws_vpc.main.id

  health_check {
    path                = var.health_check_path
    matcher             = "200-399"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 3
    unhealthy_threshold = 3
  }

  tags = local.tags
}

resource "aws_lb_target_group_attachment" "app" {
  for_each = aws_instance.app

  target_group_arn = aws_lb_target_group.app.arn
  target_id        = each.value.id
  port             = var.app_port
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.app.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.acm_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}
```

`name` on `aws_lb` and `aws_lb_target_group` is limited to 32 characters. The ALB spreads requests across both
instances; automatic scaling of the application tier remains out of scope.

**Outputs:** ALB DNS name and ARN, target group ARN.

---

## 8. S3 Artifact Bucket

### 8.1 Requirements

The bucket stores the Spring Boot application JAR. EC2 instances download it through the **S3 gateway endpoint**, so the
traffic never leaves the AWS network.

| Setting          | Value                                                                                                        |
|------------------|--------------------------------------------------------------------------------------------------------------|
| Name             | `<project>-<env>-artifacts-<random-suffix>` (globally unique; one value from a Terraform resource attribute) |
| Access           | Block Public Access on; versioning on; server-side encryption on (SSE-S3); TLS-only bucket policy            |
| Read access      | Instance role: `s3:GetObject` on this bucket only (section 4.6)                                              |
| Gateway endpoint | `com.amazonaws.<region>.s3`, attached to the application route tables, with an endpoint policy               |
| Endpoint policy  | Allows the application role to read this bucket, plus the Amazon Linux 2023 package repository bucket        |

### 8.2 Terraform

```hcl
resource "random_id" "bucket" {
  byte_length = 4
}

resource "aws_s3_bucket" "artifacts" {
  bucket = "${var.name}-${var.environment}-artifacts-${random_id.bucket.hex}"
  tags   = local.tags
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

data "aws_iam_policy_document" "artifacts" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"
    actions = ["s3:*"]
    resources = [aws_s3_bucket.artifacts.arn, "${aws_s3_bucket.artifacts.arn}/*"]

    principals {
      type = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  policy = data.aws_iam_policy_document.artifacts.json
  depends_on = [aws_s3_bucket_public_access_block.artifacts]
}
```

SSE-KMS with the project key is a valid alternative. It additionally requires `kms:Decrypt` on the key for the instance
role (condition `kms:ViaService = s3.<region>.amazonaws.com`) and a KMS interface endpoint if the NAT Gateways are
removed.

### 8.3 Gateway VPC endpoint

The S3 gateway endpoint adds a route to the application route tables that sends S3 traffic through the endpoint instead
of through the internet. Restrict it with a custom endpoint policy.

```hcl
data "aws_iam_policy_document" "s3_endpoint" {
  statement {
    sid = "AllowArtifactBucketToApplicationRole"
    actions = ["s3:GetObject", "s3:ListBucket"]
    resources = [aws_s3_bucket.artifacts.arn, "${aws_s3_bucket.artifacts.arn}/*"]

    principals {
      type = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:PrincipalArn"
      values = [aws_iam_role.app.arn]
    }
  }

  statement {
    sid = "AllowAmazonLinuxRepositories"
    actions = ["s3:GetObject"]
    resources = ["arn:aws:s3:::al2023-repos-${var.region}-de612dc2/*"]

    principals {
      type = "*"
      identifiers = ["*"]
    }
  }
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [for rt in aws_route_table.app : rt.id]
  policy            = data.aws_iam_policy_document.s3_endpoint.json

  tags = { Name = "${var.name}-s3" }
}
```

> The draft's endpoint policy allowed only the artifact bucket. Amazon Linux 2023 serves its `dnf` repositories from an
> AWS-owned S3 bucket, and that traffic also passes through the gateway endpoint. Without the second statement, package
> installation in `user_data` fails.

**Outputs:** bucket name and ARN, S3 endpoint ID.

---

## 9. Aurora PostgreSQL Data Tier

### 9.1 Requirements

| Setting        | Value                                                                                                                        |
|----------------|------------------------------------------------------------------------------------------------------------------------------|
| Engine         | Aurora PostgreSQL (`var.aurora_engine_version`; pin a currently supported release)                                           |
| Topology       | 1 writer + 2 readers (`var.aurora_reader_count`), one instance per AZ in the data subnets                                    |
| Instance class | `var.aurora_instance_class` (current generation, for example `db.r7g.large`); size per environment                           |
| Network        | DB subnet group on the three data subnets; not publicly accessible; no internet route                                        |
| Access control | `aurora-sg`: TCP 5432 only from `ec2-app-sg`                                                                                 |
| Encryption     | At rest with the KMS key; in transit enforced with `rds.force_ssl = 1`                                                       |
| Credentials    | Random master password in a Secrets Manager secret (KMS-encrypted), rotated every 30 days by a rotation Lambda (section 9.5) |
| Backups        | 30-day retention, backup window `03:00-04:00`, maintenance window `sun:04:00-sun:05:00`                                      |
| Monitoring     | Enhanced Monitoring (60 s) through an IAM role, Performance Insights (7-day retention), `postgresql` logs to CloudWatch      |
| Protection     | Deletion protection and a final snapshot in `prod`; both off in `dev` so that `terraform destroy` works                      |

### 9.2 Security group, subnet group and parameter group

```hcl
resource "aws_security_group" "aurora" {
  name_prefix = "${var.name}-aurora-"
  description = "Aurora PostgreSQL cluster"
  vpc_id      = aws_vpc.main.id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "aurora_from_app" {
  security_group_id            = aws_security_group.aurora.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "PostgreSQL from application"
}

resource "aws_vpc_security_group_egress_rule" "app_to_aurora" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.aurora.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "PostgreSQL to Aurora"
}

resource "aws_db_subnet_group" "aurora" {
  name        = "${var.name}-aurora"
  description = "Private data subnets for ${var.name}"
  subnet_ids  = [for key, subnet in aws_subnet.tier : subnet.id if startswith(key, "data-")]
}

resource "aws_rds_cluster_parameter_group" "aurora" {
  name   = "${var.name}-aurora-pg"
  family = "aurora-postgresql${split(".", var.aurora_engine_version)[0]}"

  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }
}
```

Clients should connect with `sslmode=verify-full` and the RDS CA bundle.

### 9.3 Cluster, instances and credentials

The master password is **not** managed by RDS (`manage_master_user_password` is not used). Terraform generates it with
`random_password`, stores it in a **Secrets Manager** secret encrypted with the project KMS key and passes it to the
cluster. The secret uses the JSON layout that the Secrets Manager PostgreSQL rotation function expects (`username`,
`password`, `engine`, `host`, `port`, `dbname`), so the application and the rotation function share one secret.

Two settings keep Terraform from fighting the rotation: `ignore_changes = [master_password]` on the cluster and
`ignore_changes = [secret_string]` on the secret version. The first password is stored in the Terraform state (as for
the
Redis AUTH token), so the state bucket must be encrypted and access-restricted.

```hcl
locals {
  aurora_instance_ids = [for i in range(1 + var.aurora_reader_count) : "${var.name}-aurora-${i + 1}"]
}

# RDS exports PostgreSQL logs to this fixed name; creating it first lets us set KMS encryption and retention
resource "random_password" "db" {
  length           = 32
  special          = true
  override_special = "!#$%^&*()-_=+[]{}<>:?" # RDS does not allow / @ " or spaces
}

resource "aws_secretsmanager_secret" "db" {
  name                    = "${var.environment}/${var.name}/aurora/master"
  description             = "Aurora PostgreSQL master credentials"
  kms_key_id              = aws_kms_key.redis.arn
  recovery_window_in_days = var.environment == "prod" ? 30 : 0

  tags = local.tags
}

resource "aws_cloudwatch_log_group" "aurora_postgresql" {
  name              = "/aws/rds/cluster/${var.name}-aurora/postgresql"
  retention_in_days = 30
  kms_key_id        = aws_kms_key.redis.arn
}

resource "aws_rds_cluster" "aurora" {
  cluster_identifier = "${var.name}-aurora"
  engine             = "aurora-postgresql"
  engine_version     = var.aurora_engine_version
  database_name      = var.db_name
  master_username    = "dbadmin"

  master_password = random_password.db.result

  db_subnet_group_name            = aws_db_subnet_group.aurora.name
  vpc_security_group_ids = [aws_security_group.aurora.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.aurora.name

  storage_encrypted = true
  kms_key_id        = aws_kms_key.redis.arn

  backup_retention_period      = 30
  preferred_backup_window      = "03:00-04:00"
  preferred_maintenance_window = "sun:04:00-sun:05:00"
  copy_tags_to_snapshot        = true

  enabled_cloudwatch_logs_exports = ["postgresql"]

  deletion_protection       = var.environment == "prod"
  skip_final_snapshot       = var.environment != "prod"
  final_snapshot_identifier = var.environment == "prod" ? "${var.name}-aurora-final" : null

  tags = local.tags
  depends_on = [aws_cloudwatch_log_group.aurora_postgresql]

  lifecycle {
    # The rotation function changes the password after creation; Terraform must not reset it
    ignore_changes = [master_password]
  }
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id

  secret_string = jsonencode({
    username = aws_rds_cluster.aurora.master_username
    password = random_password.db.result
    engine   = "postgres"
    host     = aws_rds_cluster.aurora.endpoint
    port     = 5432
    dbname   = aws_rds_cluster.aurora.database_name
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}

data "aws_iam_policy_document" "rds_monitoring_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type = "Service"
      identifiers = ["monitoring.rds.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "rds_monitoring" {
  name               = "${var.name}-rds-enhanced-monitoring"
  assume_role_policy = data.aws_iam_policy_document.rds_monitoring_assume.json
}

resource "aws_iam_role_policy_attachment" "rds_monitoring" {
  role       = aws_iam_role.rds_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

resource "aws_rds_cluster_instance" "aurora" {
  count = length(local.aurora_instance_ids)

  identifier         = local.aurora_instance_ids[count.index]
  cluster_identifier = aws_rds_cluster.aurora.id
  engine             = aws_rds_cluster.aurora.engine
  engine_version     = aws_rds_cluster.aurora.engine_version
  instance_class     = var.aurora_instance_class
  availability_zone  = local.azs[count.index % length(local.azs)]
  promotion_tier     = count.index

  publicly_accessible                   = false
  auto_minor_version_upgrade            = true
  monitoring_interval                   = 60
  monitoring_role_arn                   = aws_iam_role.rds_monitoring.arn
  performance_insights_enabled          = true
  performance_insights_kms_key_id       = aws_kms_key.redis.arn
  performance_insights_retention_period = 7

  tags = local.tags
}
```

The first instance starts as the writer; after a failover any instance can be the writer, so instance names do not imply
a role. Applications use the **cluster endpoint** for writes and the **reader endpoint** for reads.

### 9.4 Publishing connection details

```hcl
resource "aws_ssm_parameter" "db_writer_endpoint" {
  name  = "/${var.environment}/${var.name}/db/writer-endpoint"
  type  = "String"
  value = aws_rds_cluster.aurora.endpoint
}

resource "aws_ssm_parameter" "db_reader_endpoint" {
  name  = "/${var.environment}/${var.name}/db/reader-endpoint"
  type  = "String"
  value = aws_rds_cluster.aurora.reader_endpoint
}

output "db_secret_arn" {
  value = aws_secretsmanager_secret.db.arn
}

output "db_port_forward_command" {
  value = "aws ssm start-session --target ${aws_instance.app["writer"].id} --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters 'host=${aws_rds_cluster.aurora.endpoint},portNumber=5432,localPortNumber=5432'"
}
```

### 9.5 Credential rotation

The secret is rotated every **30 days** by the AWS-provided single-user PostgreSQL rotation function, deployed from the
Serverless Application Repository. The function runs in the private application subnets and needs only two network
paths:
TCP 5432 to Aurora, and HTTPS to Secrets Manager through the existing interface endpoint (private DNS enabled).

```hcl
resource "aws_security_group" "rotation" {
  name_prefix = "${var.name}-rotation-"
  description = "Secrets Manager rotation function for Aurora"
  vpc_id      = aws_vpc.main.id

  lifecycle {
    create_before_destroy = true
  }
}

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

resource "aws_vpc_security_group_ingress_rule" "aurora_from_rotation" {
  security_group_id            = aws_security_group.aurora.id
  referenced_security_group_id = aws_security_group.rotation.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "PostgreSQL from the rotation function"
}

resource "aws_vpc_security_group_ingress_rule" "vpce_from_rotation" {
  security_group_id            = aws_security_group.vpce.id
  referenced_security_group_id = aws_security_group.rotation.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "HTTPS from the rotation function"
}

resource "aws_serverlessapplicationrepository_cloudformation_stack" "db_rotation" {
  name           = "${var.name}-aurora-rotation"
  application_id = "arn:aws:serverlessrepo:us-east-1:297356227824:applications/SecretsManagerRDSPostgreSQLRotationSingleUser"
  capabilities = ["CAPABILITY_IAM", "CAPABILITY_RESOURCE_POLICY"]

  parameters = {
    functionName        = "${var.name}-aurora-rotation"
    endpoint            = "https://secretsmanager.${var.region}.amazonaws.com"
    vpcSubnetIds = join(",", [for key, subnet in aws_subnet.tier : subnet.id if startswith(key, "app-")])
    vpcSecurityGroupIds = aws_security_group.rotation.id
    kmsKeyArn           = aws_kms_key.redis.arn
    excludeCharacters   = "/@\"'\\ "
  }
}

resource "aws_secretsmanager_secret_rotation" "db" {
  secret_id           = aws_secretsmanager_secret.db.id
  rotation_lambda_arn = aws_serverlessapplicationrepository_cloudformation_stack.db_rotation.outputs["RotationLambdaARN"]

  rotation_rules {
    automatically_after_days = 30
  }

  depends_on = [
    aws_secretsmanager_secret_version.db,
    aws_rds_cluster_instance.aurora,
  ]
}
```

Notes:

- The rotation starts as soon as it is enabled, so the Aurora instances and the secret version must exist first (see
  `depends_on`).
- Confirm the stack output name (`RotationLambdaARN`) and the application's current version in the Serverless
  Application
  Repository when you first apply.
- The single-user strategy changes the password of the same database user, so a connection attempt made during the
  switch can fail once. Applications must read the secret at connection time (or retry with a fresh read on an
  authentication error) and must not cache the password. For zero-downtime rotation, use the alternating-users function
  with
  a second database user instead.
- Setting `rds.force_ssl = 1` (section 9.2) is compatible with the rotation function, which connects over TLS.

**Outputs:** cluster and reader endpoints, credentials secret ARN (never the value), SSM port-forwarding command.

---

## 10. Observability

### 10.1 Log groups

| Log group                                   | Content                                  | Retention | Encryption |
|---------------------------------------------|------------------------------------------|-----------|------------|
| `/elasticache/<name>/slow-log`              | Redis slow log (JSON)                    | 30 days   | KMS key    |
| `/elasticache/<name>/engine-log`            | Redis engine log (JSON)                  | 30 days   | KMS key    |
| `/aws/ec2/<name>/app-tier`                  | Application logs from the EC2 instances  | 30 days   | KMS key    |
| `/aws/rds/cluster/<name>-aurora/postgresql` | Aurora PostgreSQL logs (exported by RDS) | 30 days   | KMS key    |

Set `retention_in_days` explicitly and export to S3 if longer retention is required for compliance. The log groups must
exist before the replication group references them (Terraform infers this from the references).

The application log group is created with Terraform and referenced by the instance role (section 4.6):

```hcl
resource "aws_cloudwatch_log_group" "app" {
  name              = "/aws/ec2/${var.name}/app-tier"
  retention_in_days = 30
  kms_key_id        = aws_kms_key.redis.arn
}
```

The Aurora log group name is fixed by RDS (`/aws/rds/cluster/<cluster-identifier>/postgresql`). The original draft used
a custom
name (`/aws/aurora/postgresql/...`), which RDS cannot export to. Section 9.3 creates the log group under the required
name
before the cluster, so that it is KMS-encrypted and has an explicit retention period.

| Telemetry                   | Source                                   | Setting                                                 |
|-----------------------------|------------------------------------------|---------------------------------------------------------|
| EC2 detailed monitoring     | `aws_instance.app` (`monitoring = true`) | 1-minute metrics                                        |
| Aurora Enhanced Monitoring  | `aws_rds_cluster_instance.aurora`        | 60-second OS metrics through the monitoring role        |
| Aurora Performance Insights | `aws_rds_cluster_instance.aurora`        | 7-day retention, encrypted with the KMS key             |
| API audit                   | AWS CloudTrail (account level)           | Assumed in section 1.4; not provisioned by this project |

### 10.2 Redis alarms and notifications

Create an SNS topic (or accept an existing one through `var.alarm_sns_topic_arn`) and **one alarm per metric per node**.
With cluster mode enabled, node IDs follow `<name>-<shard 0001..>-<node 001..>`; with 3 shards and 2 replicas each shard
has 3 nodes (one primary and two replicas). Generate the IDs dynamically instead of hard-coding a single cluster ID, as
the original draft did.

| Alarm                         | Metric (`AWS/ElastiCache`)            | Threshold               | Why                                  |
|-------------------------------|---------------------------------------|-------------------------|--------------------------------------|
| CPU                           | `EngineCPUUtilization`                | > 75 %                  | The Redis engine thread is saturated |
| Memory                        | `DatabaseMemoryUsagePercentage`       | > 80 %                  | Risk of evictions or write failures  |
| Connections                   | `CurrConnections`                     | > 1000                  | Connection leak or client storm      |
| *Recommended* Evictions       | `Evictions`                           | > 0 sustained           | Dataset exceeds memory               |
| *Recommended* Replication lag | `ReplicationLag` (replica nodes only) | Tune from observed load | Replicas are falling behind          |
| *Recommended* Swap            | `SwapUsage`                           | Tune from observed load | Memory pressure                      |

Tune all thresholds from observed load.

```hcl
variable "alarm_sns_topic_arn" {
  type    = string
  default = null
}

resource "aws_sns_topic" "alerts" {
  count = var.alarm_sns_topic_arn == null ? 1 : 0
  name  = "${var.name}-redis-alerts"
}

locals {
  alarm_sns_topic_arn = coalesce(var.alarm_sns_topic_arn, one(aws_sns_topic.alerts[*].arn))

  # One entry per node: <name>-<shard>-<node>
  redis_node_ids = [
    for p in setproduct(range(1, var.num_node_groups + 1), range(1, var.replicas_per_node_group + 2)) :
    format("%s-%04d-%03d", var.name, p[0], p[1])
  ]

  redis_alarms = {
    cpu = {
      metric    = "EngineCPUUtilization"
      threshold = 75
      desc      = "Redis engine CPU utilization is high"
    }
    memory = {
      metric    = "DatabaseMemoryUsagePercentage"
      threshold = 80
      desc      = "Redis memory utilization is high"
    }
    connections = {
      metric    = "CurrConnections"
      threshold = 1000
      desc      = "Redis connection count is high"
    }
  }

  alarm_matrix = {
    for p in setproduct(keys(local.redis_alarms), local.redis_node_ids) :
    "${p[0]}-${p[1]}" => { alarm = p[0], node = p[1] }
  }
}

resource "aws_cloudwatch_metric_alarm" "redis" {
  for_each = local.alarm_matrix

  alarm_name          = "redis-${each.value.alarm}-${each.value.node}"
  alarm_description   = local.redis_alarms[each.value.alarm].desc
  namespace           = "AWS/ElastiCache"
  metric_name         = local.redis_alarms[each.value.alarm].metric
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = local.redis_alarms[each.value.alarm].threshold
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions = [local.alarm_sns_topic_arn]
  ok_actions = [local.alarm_sns_topic_arn]

  dimensions = {
    CacheClusterId = each.value.node
  }
}
```

If the SNS topic is encrypted with a customer-managed key, that key's policy must allow `cloudwatch.amazonaws.com` to
use it, otherwise alarm notifications fail silently.

**Outputs:** SNS topic ARN, alarm names.

### 10.3 Aurora and ALB alarms

The alarms reuse the SNS topic from section 10.2 and the same `notBreaching` handling of missing data.

| Alarm                     | Namespace / metric                               | Threshold               | Why                                              |
|---------------------------|--------------------------------------------------|-------------------------|--------------------------------------------------|
| Aurora CPU                | `AWS/RDS` `CPUUtilization` (per instance)        | > 80 %                  | Instance is saturated                            |
| Aurora connections        | `AWS/RDS` `DatabaseConnections` (per instance)   | > 500                   | Connection leak or storm (tune to the class)     |
| Aurora freeable memory    | `AWS/RDS` `FreeableMemory` (per instance)        | < 512 MiB               | Memory pressure                                  |
| *Recommended* Replica lag | `AWS/RDS` `AuroraReplicaLag` (reader instances)  | Tune from observed load | Readers return stale data                        |
| ALB unhealthy targets     | `AWS/ApplicationELB` `UnHealthyHostCount`        | > 0 for 3 minutes       | A target fails its health check                  |
| ALB target 5xx            | `AWS/ApplicationELB` `HTTPCode_Target_5XX_Count` | > 10 in 5 minutes       | Application errors                               |
| *Recommended* ALB 5xx     | `AWS/ApplicationELB` `HTTPCode_ELB_5XX_Count`    | > 0 sustained           | Load balancer cannot reach or serve from targets |

```hcl
locals {
  aurora_alarms = {
    cpu = {
      metric     = "CPUUtilization"
      threshold  = 80
      comparison = "GreaterThanThreshold"
      desc       = "Aurora instance CPU utilization is high"
    }
    connections = {
      metric     = "DatabaseConnections"
      threshold  = 500
      comparison = "GreaterThanThreshold"
      desc       = "Aurora connection count is high"
    }
    memory = {
      metric     = "FreeableMemory"
      threshold = 536870912 # 512 MiB in bytes
      comparison = "LessThanThreshold"
      desc       = "Aurora freeable memory is low"
    }
  }

  aurora_alarm_matrix = {
    for p in setproduct(keys(local.aurora_alarms), local.aurora_instance_ids) :
    "${p[0]}-${p[1]}" => { alarm = p[0], instance = p[1] }
  }
}

resource "aws_cloudwatch_metric_alarm" "aurora" {
  for_each = local.aurora_alarm_matrix

  alarm_name          = "aurora-${each.value.alarm}-${each.value.instance}"
  alarm_description   = local.aurora_alarms[each.value.alarm].desc
  namespace           = "AWS/RDS"
  metric_name         = local.aurora_alarms[each.value.alarm].metric
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = local.aurora_alarms[each.value.alarm].threshold
  comparison_operator = local.aurora_alarms[each.value.alarm].comparison
  treat_missing_data  = "notBreaching"
  alarm_actions = [local.alarm_sns_topic_arn]
  ok_actions = [local.alarm_sns_topic_arn]

  dimensions = {
    DBInstanceIdentifier = each.value.instance
  }
}

resource "aws_cloudwatch_metric_alarm" "alb_unhealthy_hosts" {
  alarm_name          = "alb-unhealthy-hosts-${var.name}"
  alarm_description   = "At least one ALB target is unhealthy"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions = [local.alarm_sns_topic_arn]
  ok_actions = [local.alarm_sns_topic_arn]

  dimensions = {
    LoadBalancer = aws_lb.app.arn_suffix
    TargetGroup  = aws_lb_target_group.app.arn_suffix
  }
}

resource "aws_cloudwatch_metric_alarm" "alb_target_5xx" {
  alarm_name          = "alb-target-5xx-${var.name}"
  alarm_description   = "Application targets are returning 5xx responses"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_Target_5XX_Count"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 10
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions = [local.alarm_sns_topic_arn]
  ok_actions = [local.alarm_sns_topic_arn]

  dimensions = {
    LoadBalancer = aws_lb.app.arn_suffix
  }
}
```

**Outputs:** alarm names.

---

## 11. Terraform Standards and CI/CD

### 11.1 Conventions

| Area          | Standard                                                                                                                                 |
|---------------|------------------------------------------------------------------------------------------------------------------------------------------|
| Versions      | Pin `required_version` and the `aws` and `random` providers; commit `.terraform.lock.hcl`                                                |
| State         | Remote S3 backend with SSE-KMS, versioning, public access blocked and state locking (native S3 lockfile on Terraform 1.10+, or DynamoDB) |
| Secrets       | Never in `.tfvars` or outputs; mark sensitive values `sensitive = true`                                                                  |
| Tagging       | `default_tags` on the provider: `Project`, `Environment`, `Owner`, `ManagedBy = "terraform"`                                             |
| Naming        | `<project>-<environment>-<resource>`; consistent across all resources                                                                    |
| Environments  | One state per environment; differences only in `.tfvars`                                                                                 |
| Quality gates | `terraform fmt`, `terraform validate`, `tflint`, and a policy/security scanner (for example Checkov or Trivy)                            |

### 11.2 Input variables

| Variable                     | Type         | Default            | Description                                                |
|------------------------------|--------------|--------------------|------------------------------------------------------------|
| `name`                       | string       | n/a                | Project/resource name prefix                               |
| `environment`                | string       | n/a                | `dev`, `staging` or `prod`                                 |
| `region`                     | string       | `us-east-1`        | AWS region                                                 |
| `vpc_cidr`                   | string       | `10.0.0.0/16`      | VPC CIDR block                                             |
| `engine_version`             | string       | `7.1`              | ElastiCache for Redis engine version                       |
| `node_type`                  | string       | `cache.t4g.small`  | Cache node type (`cache.r7g.large` in prod)                |
| `num_node_groups`            | number       | `3`                | Number of shards                                           |
| `replicas_per_node_group`    | number       | `2`                | Replicas per shard                                         |
| `app_instance_type`          | string       | `t3.large`         | EC2 application instance type                              |
| `allowed_security_group_ids` | list(string) | `[]`               | Additional security groups allowed to reach Redis          |
| `alarm_sns_topic_arn`        | string       | `null`             | Existing SNS topic; a new one is created when `null`       |
| `app_port`                   | number       | `8080`             | Port the application listens on; target of the ALB         |
| `health_check_path`          | string       | `/actuator/health` | ALB target group health check path                         |
| `acm_certificate_arn`        | string       | n/a                | ACM certificate for the ALB HTTPS listener                 |
| `aurora_engine_version`      | string       | `16.4`             | Aurora PostgreSQL engine version (pin a supported release) |
| `aurora_instance_class`      | string       | `db.r7g.large`     | Aurora instance class                                      |
| `aurora_reader_count`        | number       | `2`                | Number of Aurora readers (one writer is always created)    |
| `db_name`                    | string       | `appdb`            | Initial database name                                      |

### 11.3 CI/CD pipeline (GitHub Actions with OIDC)

The pipeline in the diagram flows **code commit and push, GitHub, GitHub Actions, AWS**. GitHub Actions assumes an IAM
role through an **OIDC identity provider**, so no long-lived AWS access keys are stored in GitHub.

| Event           | Jobs                                                                                                       |
|-----------------|------------------------------------------------------------------------------------------------------------|
| Pull request    | `fmt -check`, `init`, `validate`, `tflint`, security scan, `plan` (posted to the PR)                       |
| Merge to `main` | `apply` to `dev` automatically; `apply` to `prod` behind a manual approval (GitHub Environment protection) |

Trust policy for the deployment role. Restrict the `sub` claim to the repository and branch or environment, and use
separate roles for plan (read-only) and apply:

```hcl
data "aws_iam_policy_document" "github_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values = ["repo:<org>/<repo>:ref:refs/heads/main"]
    }
  }
}
```

Workflow outline (pin actions to current major versions or commit SHAs):

```yaml
name: terraform
on:
  pull_request:
  push:
    branches: [ main ]

permissions:
  id-token: write
  contents: read
  pull-requests: write

jobs:
  plan:
    if: github.event_name == 'pull_request'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
      - uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: arn:aws:iam::<account-id>:role/<name>-github-plan
          aws-region: us-east-1
      - run: terraform fmt -check -recursive
      - run: terraform init
        working-directory: environments/dev
      - run: terraform validate
        working-directory: environments/dev
      - run: terraform plan -input=false -var-file=dev.tfvars
        working-directory: environments/dev

  apply-dev:
    if: github.event_name == 'push'
    runs-on: ubuntu-latest
    environment: dev
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
      - uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: arn:aws:iam::<account-id>:role/<name>-github-apply
          aws-region: us-east-1
      - run: terraform init
        working-directory: environments/dev
      - run: terraform apply -input=false -auto-approve -var-file=dev.tfvars
        working-directory: environments/dev
```

---

## 12. Implementation Plan

Terraform resolves the real creation order from resource references. The phases below are the recommended **review and
delivery order** (for example one pull request per phase) and show what depends on what. The last column maps each phase
to the step numbers of the original draft.

| Phase                          | Deliverable                                                                                                                     | Depends on | Original steps                    |
|--------------------------------|---------------------------------------------------------------------------------------------------------------------------------|------------|-----------------------------------|
| 0. Bootstrap                   | State bucket, GitHub OIDC provider and roles, repository and pipeline                                                           | n/a        | n/a                               |
| 1. Network                     | VPC, subnets (all tiers), Internet Gateway, NAT Gateways, route tables, subnet groups                                           | 0          | 1, 2, 3                           |
| 2. Security baseline           | KMS key and alias, security groups and rules (incl. `alb-sg`, `aurora-sg`), NACLs                                               | 1          | 4, 5, 7                           |
| 3. Secrets, endpoints and logs | AUTH token and secret, interface VPC endpoints, CloudWatch log groups (Redis, app, Aurora)                                      | 2          | 6, 8, 17, 19, 20, 21 (log groups) |
| 4. Artifact storage            | S3 artifact bucket and S3 gateway endpoint with endpoint policy                                                                 | 1, 2       | 13, 14                            |
| 5. Cache                       | Parameter group, replication group, SSM parameters                                                                              | 1, 2, 3    | 9, 10                             |
| 6. Data tier                   | Aurora cluster and instances, parameter group, enhanced monitoring role, credentials secret and rotation Lambda, SSM parameters | 1, 2, 3    | 15, 16                            |
| 7. Access tier                 | IAM role, policies and instance profile, EC2 writer and reader                                                                  | 3, 4, 5, 6 | 12, 18                            |
| 8. Load balancer               | ALB, target group and attachments, listeners (80 redirect, 443)                                                                 | 1, 2, 7    | 11                                |
| 9. Monitoring                  | SNS topic, alarms for Redis, Aurora and ALB, app log group                                                                      | 5, 6, 7, 8 | 19, 21 (alarms)                   |
| 10. Validation                 | Run the acceptance tests in section 13                                                                                          | 0 to 9     | n/a                               |

---

## 13. Validation and Acceptance Criteria

| #   | Test                                  | How                                                                                                                                                | Expected result                                                                                                                           |
|-----|---------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------|
| T1  | Infrastructure is stable              | `terraform plan` after apply                                                                                                                       | "No changes"                                                                                                                              |
| T2  | No public exposure                    | Inspect instances, cache nodes and security groups                                                                                                 | No public IPs; no `0.0.0.0/0` ingress on `redis-sg` or `ec2-app-sg`; no SSH rule                                                          |
| T3  | Shell access works                    | `aws ssm start-session --target <instance-id>`                                                                                                     | Session opens with no bastion or key pair                                                                                                 |
| T4  | Write and read through TLS            | Run the writer sample on the writer instance, then the reader sample on the reader instance (section 6.3)                                          | Reader returns the value the writer stored                                                                                                |
| T5  | Network isolation                     | Attempt `nc -zv <endpoint> 6379` from a host outside `ec2-app-sg`                                                                                  | Connection times out                                                                                                                      |
| T6  | TLS enforced                          | Connect without TLS                                                                                                                                | Connection refused or fails                                                                                                               |
| T7  | Authentication enforced               | Connect with a wrong token                                                                                                                         | `AUTH` error                                                                                                                              |
| T8  | Failover                              | `aws elasticache test-failover --replication-group-id <name> --node-group-id 0001`                                                                 | A replica is promoted; the client recovers after a topology refresh                                                                       |
| T9  | Logs delivered                        | Run `SLOWLOG`-triggering commands; run a SQL statement on Aurora; check CloudWatch                                                                 | Redis, application and Aurora entries appear in the encrypted log groups                                                                  |
| T10 | Alerts reach people                   | `aws cloudwatch set-alarm-state` on one Redis, one Aurora and one ALB alarm                                                                        | SNS notification is delivered for each                                                                                                    |
| T11 | ALB serves HTTPS                      | `curl -I http://<alb-dns>` and `curl -I https://<alb-dns>`                                                                                         | HTTP returns 301 to HTTPS; HTTPS returns a response from a healthy target; targets show `healthy`                                         |
| T12 | Cache-aside and Aurora isolation      | From an instance, request a key that is not cached, then repeat the request. From a host outside `ec2-app-sg`, run `nc -zv <aurora-endpoint> 5432` | First request reads Aurora and fills Redis; second is served from Redis; the outside host times out; connections without TLS are rejected |
| T13 | Artifact download through S3 endpoint | Upload `app/app.jar`, then run `aws s3 cp` on an instance; try another bucket                                                                      | The JAR downloads; the other bucket is denied by the endpoint policy                                                                      |
| T14 | Credential rotation                   | `aws secretsmanager rotate-secret --secret-id <db-secret-arn>`, then connect with the new secret value                                             | Rotation succeeds; the new password works and the old one is rejected; the application reconnects                                         |
| T15 | Static analysis                       | Run the policy/security scanner in CI                                                                                                              | No high or critical findings (or documented exceptions)                                                                                   |
| T16 | Clean teardown                        | `terraform destroy` in dev                                                                                                                         | All resources removed; no orphaned ENIs, log groups or snapshots                                                                          |

---

## 14. Risks, Open Items and Diagram Corrections

### 14.1 Risks

| Risk                                                                                                  | Impact                                   | Mitigation                                                                                                                          |
|-------------------------------------------------------------------------------------------------------|------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------|
| AUTH token stored in Terraform state                                                                  | Secret exposure through state access     | Encrypted state bucket, least-privilege access, consider RBAC users/user groups                                                     |
| Cluster mode incompatible with the application's client or multi-key operations                       | Runtime errors                           | Use cluster-aware clients; design keys with hash tags; test in dev                                                                  |
| Over-strict NACLs break replication or failover                                                       | Outage during failover                   | Validate in dev; allow cache-subnet-to-cache-subnet traffic                                                                         |
| Nine cache nodes, three Aurora instances, an ALB and three NAT Gateways are costly outside production | Budget overrun                           | Smaller topology (fewer shards, one reader, one NAT) in dev through `.tfvars`                                                       |
| NAT dependency for package installation                                                               | Extra cost and an egress path            | Bake a custom AMI and remove NAT and the `0.0.0.0/0` egress rule                                                                    |
| Terraform role lacks KMS grant permissions                                                            | `apply` fails creating the cluster       | Grant `kms:CreateGrant`, `kms:DescribeKey`, `kms:Decrypt` to the CI/CD role                                                         |
| Aurora master secret rotates while the application holds a cached password                            | Authentication failures after rotation   | Read the secret at connect time or on failure; do not cache indefinitely                                                            |
| Aurora master password is stored in the Terraform state                                               | Exposure through state access            | Encrypt and restrict the state bucket; the password is rotated every 30 days and `ignore_changes` stops Terraform from resetting it |
| Rotation function cannot reach Aurora or Secrets Manager                                              | Rotation fails and the secret goes stale | `rotation-sg` rules (section 9.5), interface endpoint with private DNS; test T14                                                    |
| Aurora deletion protection or final snapshot blocks `terraform destroy`                               | Failed teardown or orphaned snapshots    | Enable them only in `prod` (`var.environment`); disable before decommissioning                                                      |
| ACM certificate missing or not validated                                                              | ALB HTTPS listener cannot be created     | Issue and validate the certificate before phase 8; pass its ARN through `var.acm_certificate_arn`                                   |
| S3 endpoint policy too strict                                                                         | `dnf` or artifact downloads fail         | Keep the Amazon Linux repository statement; test T13 in dev                                                                         |

## 15. Monitor ElastiCache Redis with CloudWatch

### Key Metrics to Monitor

ElastiCache automatically publishes metrics to CloudWatch every 60 seconds. The most important metrics fall into four
categories:

**Memory**:

* `FreeableMemory` - available memory in bytes (alert when below 10% of total)
* `BytesUsedForCache` - total bytes used for storing data
* `SwapUsage` - should stay near zero; high swap causes latency spikes
* `DatabaseMemoryUsagePercentage` - percentage of memory used (alert above 80%)

**Performance**:

* `CacheHits` and `CacheMisses` - track hit ratio
* `GetTypeCmds` and `SetTypeCmds` - command rates
* `CurrConnections` - active connections
* `NewConnections` - connection rate (spikes indicate connection storms)

**Replication**:

* `ReplicationLag` - replica lag in seconds (alert above 10 seconds)
* `ReplicationBytes` - replication traffic

**Eviction**:

* `Evictions` - keys evicted due to maxmemory policy (should usually be 0 for databases, acceptable for caches)
* `Reclaimed` - expired keys reclaimed

### Setting Up CloudWatch Alarms

```
# Alert when freeable memory drops below 100MB
aws cloudwatch put-metric-alarm \
  --alarm-name "ElastiCache-LowMemory" \
  --alarm-description "ElastiCache Redis low memory" \
  --metric-name FreeableMemory \
  --namespace AWS/ElastiCache \
  --statistic Average \
  --period 300 \
  --threshold 104857600 \
  --comparison-operator LessThanThreshold \
  --dimensions Name=ReplicationGroupId,Value=my-cluster \
  --evaluation-periods 2 \
  --alarm-actions arn:aws:sns:us-east-1:123456789012:ops-alerts

# Alert on high replication lag
aws cloudwatch put-metric-alarm \
  --alarm-name "ElastiCache-ReplicationLag" \
  --alarm-description "Redis replica falling behind" \
  --metric-name ReplicationLag \
  --namespace AWS/ElastiCache \
  --statistic Maximum \
  --period 60 \
  --threshold 10 \
  --comparison-operator GreaterThanThreshold \
  --dimensions Name=ReplicationGroupId,Value=my-cluster \
  --evaluation-periods 3 \
  --alarm-actions arn:aws:sns:us-east-1:123456789012:ops-alerts

# Alert on swap usage
aws cloudwatch put-metric-alarm \
  --alarm-name "ElastiCache-SwapUsage" \
  --alarm-description "Redis is using swap - severe performance impact" \
  --metric-name SwapUsage \
  --namespace AWS/ElastiCache \
  --statistic Average \
  --period 60 \
  --threshold 52428800 \
  --comparison-operator GreaterThanThreshold \
  --dimensions Name=ReplicationGroupId,Value=my-cluster \
  --evaluation-periods 1 \
  --alarm-actions arn:aws:sns:us-east-1:123456789012:ops-alerts
```

### Terraform Alarms Setup

```
locals {
  cluster_id = "my-redis-cluster"
  sns_arn    = aws_sns_topic.ops_alerts.arn
}

resource "aws_cloudwatch_metric_alarm" "redis_low_memory" {
  alarm_name          = "redis-low-memory"
  alarm_description   = "Redis freeable memory below 100MB"
  namespace           = "AWS/ElastiCache"
  metric_name         = "FreeableMemory"
  statistic           = "Average"
  period              = 300
  threshold           = 104857600  # 100MB in bytes
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2

  dimensions = {
    ReplicationGroupId = local.cluster_id
  }

  alarm_actions = [local.sns_arn]
  ok_actions    = [local.sns_arn]
}

resource "aws_cloudwatch_metric_alarm" "redis_evictions" {
  alarm_name          = "redis-evictions"
  alarm_description   = "Redis is evicting keys - memory pressure"
  namespace           = "AWS/ElastiCache"
  metric_name         = "Evictions"
  statistic           = "Sum"
  period              = 300
  threshold           = 100
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3

  dimensions = {
    ReplicationGroupId = local.cluster_id
  }

  alarm_actions = [local.sns_arn]
}

resource "aws_cloudwatch_metric_alarm" "redis_cpu" {
  alarm_name          = "redis-high-cpu"
  alarm_description   = "Redis engine CPU above 80%"
  namespace           = "AWS/ElastiCache"
  metric_name         = "EngineCPUUtilization"
  statistic           = "Average"
  period              = 300
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3

  dimensions = {
    ReplicationGroupId = local.cluster_id
  }

  alarm_actions = [local.sns_arn]
}
```

### Creating a CloudWatch Dashboard

```
aws cloudwatch put-dashboard \
  --dashboard-name "ElastiCache-Redis-Overview" \
  --dashboard-body '{
    "widgets": [
      {
        "type": "metric",
        "properties": {
          "title": "Cache Hit Rate",
          "metrics": [
            ["AWS/ElastiCache", "CacheHits", "ReplicationGroupId", "my-cluster"],
            ["AWS/ElastiCache", "CacheMisses", "ReplicationGroupId", "my-cluster"]
          ],
          "period": 60,
          "stat": "Sum",
          "view": "timeSeries"
        }
      },
      {
        "type": "metric",
        "properties": {
          "title": "Memory Usage",
          "metrics": [
            ["AWS/ElastiCache", "FreeableMemory", "ReplicationGroupId", "my-cluster"],
            ["AWS/ElastiCache", "BytesUsedForCache", "ReplicationGroupId", "my-cluster"]
          ],
          "period": 60,
          "stat": "Average",
          "view": "timeSeries"
        }
      }
    ]
  }'
```

### Setting Composite Alarms

```
resource "aws_cloudwatch_composite_alarm" "redis_critical" {
  alarm_name        = "redis-critical"
  alarm_description = "Redis cluster is in critical state"

  alarm_rule = "ALARM(\"redis-low-memory\") OR ALARM(\"redis-high-cpu\") OR ALARM(\"redis-evictions\")"

  alarm_actions = [aws_sns_topic.critical_alerts.arn]
}
```

### Summary

Effective ElastiCache Redis monitoring centers on four key metric groups: memory (FreeableMemory, SwapUsage),
performance (CacheHits/Misses, connections), replication (ReplicationLag), and evictions. Set up CloudWatch alarms for
memory below 10% of total, replication lag above 10 seconds, any swap usage, and high eviction rates. A CloudWatch
dashboard combining these metrics gives you at-a-glance cluster health and allows quick identification of the root cause
when performance degrades.
