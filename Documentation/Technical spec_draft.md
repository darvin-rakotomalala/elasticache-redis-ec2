# Project: Create an Amazon ElastiCache for Redis cluster and Amazon EC2 instances to access the cluster using Terraform

**Amazon ElastiCache** is a fully managed, in-memory data store service provided by Amazon Web Services (AWS). It is
designed to enhance the performance and scalability of applications by providing a managed caching solution. ElastiCache
supports two popular in-memory caching engines: **Memcached** and **Redis**.

In this note, I explain how to connect to the ElastiCache cluster using Python/Java from an Amazon EC2 instance.
Objective is writing and read from an Amazon ElasticCache for Redis cluster.

In this project, I focus only on how to provision an Amazon ElastiCache for the Redis cluster and deploy application
example on Amazon EC2 instance in the same Amazon VPC.

---

## Architecture Overview

**Core Components**

* **Networking** — VPC with 3 AZs, public/private/database subnets.
* **Application Tier**: EC2 instances backend App Tier in private subnet with SSM agent installed (which has NAT Gateway
  to access internet). **Access via SSM only** — no bastion host, no SSH inbound rule, no public IP on the app or DB
  tiers.
* **Aurora Database** — Aurora PostgreSQL (Multi-AZ) in isolated database subnets.
* **IAM role**: Instance role with policy to allow EC2 access for S3, SSM, Aurora, KMS, Secrets Manger and CloudWatch
* **KMS** — KMS key for Aurora, Secrets Manger, CloudWatch encryption.
* **AWS Secrets Manager** — to securely store, rotate, and manage database credentials.
* **VPC endpoints**: for SSM, EC2 messages, and SSM messages.
* **Security groups**: `public-facing-sg`, `ec2-app-sg`, `aurora-sg` and SSM Interface Endpoints.
* **Security**: Security Groups, NACLs, VPC endpoints, KMS for encryption, IAM roles with the least privilege.

| Component                         | Purpose                                                                                    |
|-----------------------------------|--------------------------------------------------------------------------------------------|
| **VPC + private subnets**         | One private subnet in each of 3 Availability Zones. No internet gateway or NAT route.      |
| **Subnet group**                  | Places the cache nodes in the private subnets.                                             |
| **Security group (`redis-sg`)**   | Allows TCP 6379 only from approved application security groups.                            |
| **KMS key**                       | Customer-managed key encrypting data at rest and the CloudWatch log groups.                |
| **Secrets Manager secret**        | Stores the generated AUTH token (encryption in transit and client authentication).         |
| **ElastiCache replication group** | Redis cluster, multi-AZ, with automatic failover.                                          |
| **CloudWatch log groups**         | Receive Redis `slow-log` and `engine-log` output.                                          |
| **CloudWatch alarms + SNS topic** | Alert on CPU, memory, connections and replication health.                                  |
| **SSM Parameter Store**           | Publishes the endpoint and port for applications.                                          |
| **IAM policies**                  | Grant consumers read access to the SSM parameters and the secret (and decrypt on the key). |

Here is the architecture diagram related to the scenario we are going to address.

![alb-autoscale-ec2.png](../alb-autoscale-ec2.png)

### Traffic Flow

1. User requests → ALB (HTTPS / TLS 1.2/1.3)
2. ALB → App tier Servers → Aurora (Private IP / TLS 1.2+)
3. Response → ALB → User
4. All logs → CloudWatch, audit → CloudTrail

## Design Decisions

| Topic           | Decision                                                                        |                                                                                                                                                                                                                                                |
|-----------------|---------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Cluster mode    | **Enabled** (3 shards, 2 replicas each)                                         |                                                                                                                                                                                                                                                |
| Availability    | Multi-AZ, automatic failover                                                    |                                                                                                                                                                                                                                                |
| Node type       | Current generation (e.g. `cache.t4g.small` for dev, `cache.r7g.large` for prod) |                                                                                                                                                                                                                                                |
| Parameter group | Custom group, family `redis7`                                                   |                                                                                                                                                                                                                                                |
| Encryption      | At rest (KMS CMK) and in transit (TLS + AUTH)                                   |                                                                                                                                                                                                                                                |
| Network access  | Private only, SG-to-SG rules                                                    |
| VPC CIDR        | `10.0.0.0/16` (configurable)                                                    |

---

## Implementation steps

The ElastiCache for Redis cluster exists inside an Amazon VPC; subnet groups (collection of subnets), to be precise. The
service also requires a specific parameter group that holds key-value pairs of properties applicable to the ElastiCache
cluster. You can also determine the instance type of the cache nodes, the number of node groups, and replicas per node
group for the cluster. The cluster must be hosted on multiple availability zones to maintain high availability. The
cache nodes of the cluster accept connections on a specific port; hence, the attached security group requires an ingress
on that port. You can also enable logging (slow and engine logs) and publish them to AWS CloudWatch Logs for retrieval
and analysis. The ElastiCache cluster also requires an AWS KMS key to encrypt the data at rest and an AUTH token to
encrypt the data in transit.

---

## VPC Configuration

A VPC with at least two subnets in different Availability Zones.

**VPC**: 10.0.0.0/16

**Public Subnets with Internet gateways**

- 10.0.1.0/24 (us-east-1a)
- 10.0.2.0/24 (us-east-1b)
- 10.0.3.0/24 (us-east-1c)

**Private Subnets for EC2 Backend Application Tier server - Can reach the internet through NAT gateway**

- 10.0.11.0/24 (us-east-1a)
- 10.0.12.0/24 (us-east-1b)
- 10.0.13.0/24 (us-east-1c)

**Private Subnets for Aurora Database Tier and sensitive data - No internet access at all**

- 10.0.21.0/24 (us-east-1a)
- 10.0.22.0/24 (us-east-1b)
- 10.0.23.0/24 (us-east-1c)

**Private Subnets for ElastiCache Redis cluster - No internet access at all**

- 10.0.31.0/24 (us-east-1a)
- 10.0.32.0/24 (us-east-1b)
- 10.0.33.0/24 (us-east-1c)

- Three private subnets, one per AZ (for example `10.0.31.0/24`, `10.0.32.0/24`, `10.0.33.0/24`). No public subnets are
  needed.
- Create an `aws_elasticache_subnet_group` containing all three.
- Subnet group: `aws_elasticache_subnet_group` spans all three subnets. Reference it from your Redis cluster or
  replication group with subnet_group_name.
- Outputs: subnet IDs and subnet group name.

**Step 1 — Create an Amazon VPC and subnets to host the ElastiCache cluster, EC2 instance and Aurora database**

- CIDR: 10.0.0.0/16
- Enable DNS hostnames
- Enable DNS support (enabled by default)
- Enable Internet Gateway and a route to the internet
- Enable NAT Gateway and allocate Elastic IPs per AZ
- 3 NAT Gateways one per AZ for high availability
- Generate the outputs

**Step 2 — Create Subnets**

- Public Subnets with Internet Gateway: 10.0.1.0/24 (AZ-a), 10.0.2.0/24 (AZ-b), 10.0.3.0/24 (AZ-c)
- Enable auto-assign public IP for public subnets.
- This use case does not require internet access. But, since I am using Python3/Java to access the Amazon ElastiCache
  for the Redis cluster, there are specific libraries to install on the Amazon EC2 instance, such as `python-pip`,
  `python3`, `redis-py-cluster`, and `boto3`. The Amazon EC2 instances require internet access to install these
  libraries.
- Private Subnets for EC2 Application Tier: 10.0.11.0/24 (AZ-a), 10.0.12.0/24 (AZ-b), 10.0.13.0/24 (AZ-c)
- Application tier in private subnets can reach the internet through NAT gateway
- Private subnets for Aurora Data Tier: 10.0.21.0/24 (AZ-a), 10.0.22.0/24 (AZ-b), 10.0.23.0/24 (AZ-c)
- Database tier in private subnets no NAT and no Internet Gateway
- Create DB subnet group for Aurora database
- Private subnets for ElastiCache Redis cluster: 10.0.31.0/24 (AZ-a), 10.0.32.0/24 (AZ-b), 10.0.33.0/24 (AZ-c). The
  ElastiCache cluster does not require the public subnet at all.
- Create a subnet group to host the ElastiCache cluster. Add the private subnets to the subnet group.
- Generate the outputs

**Step 3 — Create Route Tables**

- Public Route Table routes to internet gateway
- Associate public subnets with public route table
- App tier route table in the private subnet’s route tables with a route to 0.0.0.0/0 using the NAT gateway
- For backend App tier add route to Internet Gateway
- Data tier route table in the private subnet no NAT gateway
- Associate subnets with route tables for application Backend App Tier
- Associate subnets with route tables for database Data Tier
- Generate the outputs

---

## Security Groups

***

**Step 4 — Create Security Groups**

- Each Security Groups use separate security Group rules ```aws_security_group_rule``` or
  ```aws_vpc_security_group_ingress_rule``` or ```aws_vpc_security_group_egress_rule``` resources instead of inline
  rules to avoid circular dependencies. Refer the security group instead of IP addresses
- Add Descriptions to every rule
- Security Groups for the public facing with ingress and egress for all IP addresses
- Application servers in private subnets (only accessible from the SSM)
- Security Groups for the EC2 instances with ingress from the load balancer security group only and egress to all IP
  addresses
- Databases in another private subnet (only accessible from the application servers)
- Network:
    - `public-facing-sg` Security Group — Allow 80/443 from internet (public-facing), redirect to HTTPS
        - Allow HTTP from anywhere
        - Allow HTTPS from anywhere
    - `ec2-app-sg` Security Group — Inbound from internet (only from ALB public-facing to App tier)
        - App tier can send traffic to the database
    - `aurora-sg` Security Group — Allow 5432 from `ec2-app-sg` App tier (only from app)
        - Allow PostgreSQL from backend application tier
        - The DB is isolated in private subnets; only authorized application servers can reach it (via security groups).
        - The security group attached to Aurora cluster to accept incoming database traffic exclusively from the App
          tier security group (Select the Security Group ID of App Tier)
- ```ssm-sg``` Security group for SSM Interface VPC Endpoints: allow HTTPS from the entire VPC CIDR
- Create a security group to access the ElastiCache Redis cluster `redis-sg`
- A security group controls access to an ElastiCache Redis cluster’s cache nodes. There are two blocks in a security
  group: the ingress and egress.
- Configure a Security group for ElastiCache Redis to control access to the Redis cluster `redis-sg`
    - Only from EC2 application tier
    - App tier can send traffic to the ElastiCache Redis cluster
    - Enable ingress on that port in the attached security group with the source set to the Amazon VPC’s CIDR. And for
      egress, set to 0.0.0.0/0.
    - port 6379
    - from cidr_blocks = "0.0.0.0/0"
    - Ingress: TCP **6379**, source = the application security group(s) in `var.allowed_security_group_ids`;
      description *"Redis from application"*.
    - Egress: Redis nodes need little outbound access. Prefer no rule or a narrowly scoped one; if egress is required,
      document the destination and port.
    - Do not use `0.0.0.0/0` for ingress. The original draft was contradictory here (VPC CIDR in prose, `0.0.0.0/0` in
      the rule).
    - Output: security group ID.
- Generate the outputs

**Step 5 — Create Network ACLs (Additional Layer)**

- Public subnets NACL: Allow 80, 443 inbound, Ephemeral ports (for return traffic) outbound
- Associate with public subnets
- Allow inbound from private subnets only (app tier, port = 5432)
- Allow return traffic (ephemeral ports, from_port = 1024, to_port = 65535)
- Allow isolated workloads to initiate HTTPS connections to VPC endpoints (from_port = 443, to_port = 443)
- Private subnets NACL — Deny all inbound from internet, allow VPC CIDR
- Data subnets NACL — Deny all except from application subnet CIDR
- Generate the outputs

**Step 6 — Create VPC Endpoints**

- **AWS Systems Manager Endpoints**: These three endpoints enable AWS Systems Manager to manage EC2 instances in private
  subnets without internet access. Attach it on EC2 backend server.
    * ```SSM endpoint``` - for Systems Manager API calls
    * ```SSM Messages endpoint``` - for Session Manager connections
    * ```EC2 Messages endpoint``` - used by SSM Agent in Regions that support it
- Interface endpoint for Secrets Manager to read only the database password. Attach it on EC2 backend server.
- VPC Endpoints for API Access - Use VPC endpoints for secure, private connectivity to the ElastiCache API. Application
  traffic to Redis uses the cache endpoints in your VPC:

```
resource "aws_vpc_endpoint" "elasticache" {
  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.us-east-1.elasticache"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.private_a.id, aws_subnet.private_b.id]
  security_group_ids  = [aws_security_group.vpc_endpoint.id]
  private_dns_enabled = true
}
```

- Generate the outputs

**Step 7 — Create an AWS KMS key to encrypt the cache data at rest**

- The AWS KMS key encrypts the cache data stored in the cache nodes.
- **Add an AWS KMS key policy**: The KMS key policy has two statements. The first is the default key policy, and the
  second ensures the key encrypts AWS CloudWatch Log group logs.
- Customer-managed key with `enable_key_rotation = true` and a deletion window.
- Key policy with two statements: (1) the default policy granting the account root administrative access; (2) a
  statement allowing the CloudWatch Logs service principal (`logs.<region>.amazonaws.com`) to use the key, restricted by
  an `kms:EncryptionContext:aws:logs:arn` condition to the log groups created in Step 6.
- Add an alias, for example `alias/redis-<name>`.
- Outputs: key ARN and alias.

**Step 8 — AUTH token in Secrets Manager**

- Generate the token with `random_password` (16 to 128 characters; restrict `override_special` to characters Redis
  accepts, since `@`, `"` and `/` are not allowed).
- Store it in an `aws_secretsmanager_secret` encrypted with the KMS key, and reference
  `aws_secretsmanager_secret_version.auth.secret_string` from the replication group.
- Outputs: secret ARN only (never the value).

**Step 9 — SSM Parameter Store**

- Create `/<env>/<name>/redis/endpoint` and `/<env>/<name>/redis/port` (type `String`) from the replication group's
  `configuration_endpoint_address` and `port`.
- Outputs: parameter names.

---

## Create Amazon ElastiCache Redis Cluster

**Step 10 — Create the Amazon ElastiCache for Redis cluster**

* Cluster Mode Disabled (Replication Group): For simpler use cases with a primary node and read replicas
* Parameter group and replication group

```hcl
resource "aws_elasticache_parameter_group" "redis" {
  name        = "${var.name}-redis7"
  family      = "redis7"
  description = "Parameter group for ${var.name}"

  parameter {
    name  = "cluster-enabled"
    value = "yes"
  }
}

resource "aws_elasticache_replication_group" "redis" {
  replication_group_id = var.name
  description          = "ElastiCache Redis for ${var.name}"

  engine               = "redis"
  engine_version       = var.engine_version
  node_type            = var.node_type
  port                 = 6379
  parameter_group_name = aws_elasticache_parameter_group.redis.name
  subnet_group_name    = aws_elasticache_subnet_group.this.name
  security_group_ids = [aws_security_group.redis.id]

  num_node_groups            = 3
  replicas_per_node_group    = 2
  automatic_failover_enabled = true
  multi_az_enabled           = true

  at_rest_encryption_enabled = true
  kms_key_id                 = aws_kms_key.redis.arn
  transit_encryption_enabled = true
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
}
```

Improvements over the original draft: explicit engine version, custom parameter group, backups and maintenance windows,
the KMS key referenced by ARN, and removal of `lifecycle { ignore_changes = [kms_key_id] }` and
`apply_immediately = true`, which hide drift and apply changes outside maintenance windows. Reintroduce them only with a
documented reason.

Cost note: 3 shards with 2 replicas each is **9 nodes**. Size `node_type` and topology per environment.

Outputs: replication group ID, configuration endpoint address, port.

```
resource "aws_elasticache_replication_group" "redis" {
  automatic_failover_enabled = true
  subnet_group_name          = aws_elasticache_subnet_group.elasticache_subnet.name
  replication_group_id       = var.name
  description                = "ElastiCache cluster for ${var.name}"
  node_type                  = "cache.t2.small"
  parameter_group_name       = "default.redis7.cluster.on"
  port                       = 6379
  multi_az_enabled           = true
  num_node_groups            = 3
  replicas_per_node_group    = 2
  at_rest_encryption_enabled = true
  kms_key_id                 = aws_kms_key.encryption_rest.id
  transit_encryption_enabled = true
  auth_token                 = aws_secretsmanager_secret_version.auth.secret_string
  security_group_ids         = [aws_security_group.elasticache.id]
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
  lifecycle {
    ignore_changes = [kms_key_id]
  }
  apply_immediately = true
}
```

---

## Application Load Balancer, EC2 Instance Amazon Linux server and S3 Bucket

**Step 11 — Create Application Load Balancer for distributes incoming traffic**

- ALB in three AZs
- Public-facing allow HTTP/HTTPS from anywhere, redirect to HTTPS
- Create Application Load Balancing form inbound anywhere request to EC2 backend App Tier
- Create a target group and attach the EC2 instance to the target group
- Create ALB Listener (80) and redirect to HTTPS
- Set a Health checks
- Generate the outputs

**Step 12 — Create EC2 Application Tier server in Private Subnet**

- The Amazon EC2 instances to access the ElastiCache cluster
- The last AWS cloud resources are the two Amazon EC2 instances. My idea was to create two Amazon EC2 instances, one to
  write into the ElastiCache cluster and the other to read from the ElastiCache cluster.
- Create two EC2 instances (Amazon Linux LTS server) in private subnets spread across three availability zones
- Instance type: ```t3.large```
- Attach App tier private subnet
- Attach ```ec2-app-sg``` Security Group
- Attach the EC2 instance profile
- Add ```user_data``` to install the:
    - Python 3
    - Python Redis to connect an ElastiCache from our Application
    - pip3 install redis-py-cluster
    - pip3 install boto3
    - pip3 install botocore
    - Java jdk 21
    - Enable SSM agent
- Generate the outputs

**Step 13 — Create S3 bucket for artifact storage JAR file**

- This bucket contain our Spring Boot application JAR file
- Name: `ce-dev-springboot-jar-bucket-69127`
- Create policy to allow EC2 instance to read file in this bucket
- Attach this permission on EC2 profile name

**Step 14 — Create Gateway VPC Endpoint for S3**

The S3 Gateway Endpoint is the most commonly used VPC endpoint. It adds a route to our route tables that directs S3
traffic through the endpoint instead of through the internet.

- Create Gateway VPC Endpoint for S3
- Create S3 Endpoint with Custom Policy: For better security, restrict the endpoint to specific buckets.
    - AllowSpecificBuckets: Policy restricting access to specific buckets only `ce-dev-springboot-jar-bukcet-69127`
    - AllowEC2Access
- Generate standard AWS endpoints inside the VPC for S3

---

## Amazon Aurora Database

**Step 15 — Creating Aurora Cluster with Read Replicas in Private Subnet**

**Objective**: Deploy Aurora PostgreSQL cluster with Multi-AZs.

* RDS encryption at rest with AWS KMS key
* Create an AWS KMS key and policy to encrypt/decrypt the data stored in the Database
* SSL/TLS connection In Transit
* Attach security group to allow PostgreSQL (port 5432) from application tier
* Create an IAM role for enhanced monitoring of the Aurora cluster
* Attach a DB subnet group and a parameter group for the Amazon Aurora DB cluster
* Generate outputs Database endpoint (`db_primary_endpoint`) and SSM Port Forwarding Session command

```
# Create Aurora cluster
aws rds create-db-cluster \
    --db-cluster-identifier production-aurora \
    --engine aurora-postgresql \
    --engine-version 15.3 \
    --master-username dbadmin \
    --master-user-password 'SecurePassword123!' \
    --database-name myapp \
    --db-subnet-group-name production-db-subnet \
    --vpc-security-group-ids $DB_SG \
    --backup-retention-period 30 \
    --preferred-backup-window "03:00-04:00" \
    --preferred-maintenance-window "sun:04:00-sun:05:00" \
    --enable-cloudwatch-logs-exports postgresql \
    --storage-encrypted \
    --kms-key-id alias/rds-encryption \
    --deletion-protection \
    --enable-http-endpoint \
    --backtrack-window 72 \
    --tags Key=Environment,Value=Production

# Create primary instance
aws rds create-db-instance \
    --db-instance-identifier production-aurora-primary \
    --db-instance-class db.r6g.2xlarge \
    --engine aurora-postgresql \
    --db-cluster-identifier production-aurora \
    --monitoring-interval 60 \
    --monitoring-role-arn arn:aws:iam::123456789012:role/RDSEnhancedMonitoring \
    --enable-performance-insights \
    --performance-insights-retention-period 7

# Create read replicas in different AZs
for i in 1 2 3; do
    aws rds create-db-instance \
        --db-instance-identifier production-aurora-reader-$i \
        --db-instance-class db.r6g.xlarge \
        --engine aurora-postgresql \
        --db-cluster-identifier production-aurora \
        --enable-performance-insights
done

# Get cluster endpoints
WRITER_ENDPOINT=$(aws rds describe-db-clusters \
    --db-cluster-identifier production-aurora \
    --query 'DBClusters[0].Endpoint' \
    --output text)

READER_ENDPOINT=$(aws rds describe-db-clusters \
    --db-cluster-identifier production-aurora \
    --query 'DBClusters[0].ReaderEndpoint' \
    --output text)

echo "Writer endpoint: $WRITER_ENDPOINT"
echo "Reader endpoint: $READER_ENDPOINT"
```

**Step 16 — Create Secret Manager for Aurora Database password**

- Secrets and DB credentials
- Store DB password in Secrets Manager
- Database credentials rotation (every 30 days)
- Generate random password for database
- Generate the outputs

**Step 17 — Create an AWS Secrets Manager secret to store the AUTH_TOKEN to encrypt the cache data in transit**

The `auth_token` is required to communicate with the ElastiCache cluster. I used the `random_password` resource of the
`random provider{}` to create the token.
Since this is a sensitive value, I specified an AWS Secrets Manager secret to store that and directed Terraform to fetch
the value from the Secrets Manager secret while creating the ElastiCache cluster.

---

### IAM Role and policy

**Step 18 — Create IAM Role for EC2**

* Role for EC2 to access a specific S3 bucket previously, SSM Agent ```AmazonSSMManagedInstanceCore``` and SSM Command,
  KMS key for encryption, read secrets credential in Secrets Manager, read SSM Parameter Store, Aurora access,
  ElastiCache Redis cluster access, CloudWatch to write log.
* Create Instance Profile and attach these Permissions
* Attach the IAM Role to the EC2 Instances
* An IAM policy and instance profile to access the Amazon EC2 instance

Create two least-privilege policies to attach to application roles:

- **Endpoint access:** `ssm:GetParameter` / `ssm:GetParameters` on the two parameter ARNs.
- **AUTH token access:** `secretsmanager:GetSecretValue` on the secret ARN, and `kms:Decrypt` on the KMS key (scoped via
  `kms:ViaService`).
- Generate Outputs

---

## Monitoring

**Step 19 — Create CloudWatch Log Group for App tier server**

- **Objective**: Set up comprehensive monitoring for EC2 instances App tier server
- Publish EC2 instances App tier logs to CloudWatch
- Encryption CloudWatch logs with KMS key
- Enable detailed monitoring (1-minute intervals)
- Send structured application logs to CloudWatch
- Application tier Logs ```/aws/ec2/spring-boot-backend-app-tier```
- Retention: 30 days (compliance), export to S3 for long-term storage
- This Log Group is for Spring Boot application writen to CloudWatch

**Step 20 — Aurora Database CloudWatch Log Group**

- **Objective**: Set up comprehensive monitoring for Amazon Aurora PostgreSQL.
- Publish Aurora PostgreSQL Logs to CloudWatch Logs group
- Encryption CloudWatch logs with KMS key
- Send structured application logs to CloudWatch
- Database Logs ```/aws/aurora/postgresql/spring-boot-database-tier```
- Retention: 30 days (compliance), export to S3 for long-term storage

**Step 21 — Configuring CloudWatch Alarms for ElastiCache Redis cluster**

- **Create AWS CloudWatch Log groups**: Amazon ElastiCache for Redis supports two types of logging via AWS CloudWatch
  logs: slow and engine logs.
- Enable log encryption due to the AWS KMS key policy I created in the previous step.
- Two log groups, `/elasticache/<name>/slow-log` and `/elasticache/<name>/engine-log`.
- Encrypt with the KMS key from Step 5; set explicit `retention_in_days`.
- Outputs: log group names and ARNs.

Set up monitoring and alerting for your Redis cluster. Create node-level alarms for each cache cluster ID in the
replication group:

```
resource "aws_cloudwatch_metric_alarm" "redis_cpu" {
  alarm_name          = "redis-cpu-utilization"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "EngineCPUUtilization"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = 75
  alarm_description   = "Redis CPU utilization is high"
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    CacheClusterId = "my-redis-cluster-001"
  }
}

resource "aws_cloudwatch_metric_alarm" "redis_memory" {
  alarm_name          = "redis-memory-utilization"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DatabaseMemoryUsagePercentage"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "Redis memory utilization is high"
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    CacheClusterId = "my-redis-cluster-001"
  }
}

resource "aws_cloudwatch_metric_alarm" "redis_connections" {
  alarm_name          = "redis-current-connections"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CurrConnections"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = 1000
  alarm_description   = "Redis connection count is high"
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    CacheClusterId = "my-redis-cluster-001"
  }
}
```

**CloudWatch alarms**

Create an SNS topic (or accept `var.alarm_sns_topic_arn`) and one alarm per metric per node. The draft hard-coded a
single cache cluster ID; with cluster mode enabled, node IDs follow the pattern `<name>-<shard 0001..>-<node 001..>`, so
generate them dynamically.

```hcl
locals {
  redis_node_ids = [
    for p in setproduct(range(1, 4), range(1, 4)) :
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
  for_each            = local.alarm_matrix
  alarm_name          = "redis-${each.value.alarm}-${each.value.node}"
  alarm_description   = local.redis_alarms[each.value.alarm].desc
  namespace           = "AWS/ElastiCache"
  metric_name         = local.redis_alarms[each.value.alarm].metric
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = local.redis_alarms[each.value.alarm].threshold
  comparison_operator = "GreaterThanThreshold"
  alarm_actions = [local.alarm_sns_topic_arn]
  ok_actions = [local.alarm_sns_topic_arn]

  dimensions = {
    CacheClusterId = each.value.node
  }
}
```

Recommended additions: `Evictions`, `ReplicationLag` (replicas) and `SwapUsage`. Tune thresholds from observed load.

Outputs: SNS topic ARN, alarm names.
