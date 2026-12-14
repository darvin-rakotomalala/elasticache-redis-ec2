# Amazon ElastiCache for Redis + EC2 + ALB + Aurora PostgreSQL (Terraform)

A highly available, encrypted three-tier stack on AWS, built entirely with Terraform. An Application Load Balancer
fronts
an EC2 application tier, **Amazon ElastiCache for Redis** serves frequently accessed data from memory, and **Aurora
PostgreSQL** remains the system of record. The project connects to Redis from Python and from a Spring Boot
application using Spring Cache.

---

## 💼 The Business Problem

As applications grow, the database often becomes one of the biggest performance bottlenecks. Every user request that
goes straight to the database adds to:

* ⏳ **Response time**, so users wait longer
* 🔥 **CPU utilization**, leaving less headroom for traffic peaks
* 🔌 **Database connections**, which are a limited resource
* 💸 **Infrastructure cost**, because the database has to be scaled to absorb repeated reads

Much of that work is repeated: the same data is queried again and again, even when it has not changed. The business
needs an application that stays fast and available as demand grows, without scaling the database for every new request
and without exposing its data.

## 🧩 The Challenge

Keeping frequently accessed data in memory addresses the repeated reads, but adding a cache creates its own
requirements:

| Challenge                                                     | How this project addresses it                                            |
|---------------------------------------------------------------|--------------------------------------------------------------------------|
| 🔁 The cache must survive a node or Availability Zone failure | 3 shards with 2 replicas each, Multi-AZ, automatic failover              |
| 📈 Writes must be able to scale beyond one primary node       | Redis cluster mode, which requires cluster-aware clients                 |
| 🔒 Cached and stored data must be protected                   | Private subnets, KMS encryption at rest, TLS in transit                  |
| 🔑 Credentials must not live in code                          | AUTH token and database password in Secrets Manager                      |
| 🚪 Operators need access without opening SSH                  | Session Manager, with no bastion host and no public IPs on private tiers |
| 🎯 A cache miss must still return the data                    | Cache-aside pattern with Aurora PostgreSQL as the system of record       |
| 🚨 Failures must be visible                                   | CloudWatch logs and alarms, with SNS notifications                       |
| 🤖 Environments must be repeatable and changes reviewed       | Terraform and GitHub Actions with OIDC                                   |

---

## 🎯 Project Objectives

| #                                                     | Objective                                                                                            | Success measure                                                                                                                 |
|-------------------------------------------------------|------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------|
| [O1](#-o1--highly-available-encrypted-redis-cluster)  | Provision a highly available, encrypted ElastiCache for Redis cluster in private subnets             | Multi-AZ with automatic failover; encryption at rest and in transit                                                             |
| [O2](#-o2--write-to-and-read-from-the-cluster-on-ec2) | Deploy EC2 instances in the same VPC that write to and read from the cluster                         | A writer stores a key and a reader retrieves it over TLS                                                                        |
| [O3](#-o3--private-and-least-privilege-access)        | Keep all access private and least-privilege                                                          | No public IPs on cache or app tiers; no SSH; Redis reachable only from the application security group                           |
| [O4](#-o4--terraform-and-a-reviewed-cicd-pipeline)    | Manage everything with Terraform and a reviewed CI/CD pipeline                                       | `terraform plan` is clean after apply; changes ship through pull requests                                                       |
| [O5](#-o5--observability)                             | Make the whole stack observable                                                                      | Redis, application and Aurora logs in CloudWatch; Redis, Aurora and ALB alarms delivered through SNS                            |
| [O6](#-o6--alb-aurora-and-s3)                         | Serve traffic through an ALB, persist data in Aurora and distribute the application artifact from S3 | HTTPS reaches healthy targets; a cache miss is served from Aurora and cached; the JAR downloads through the S3 gateway endpoint |

---

## 🏰 Architecture Overview

![elasticache-redis-ec2.png](elasticache-redis-ec2.png)

### 🧱 Components

| Layer                 | Component                                                                                              | Purpose                                                                                            |
|-----------------------|--------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------|
| 🌐 **Network**        | VPC `10.0.0.0/16` across 3 AZs                                                                         | Isolated network for all tiers                                                                     |
|                       | Public subnets + Internet Gateway                                                                      | Host the ALB and the NAT Gateways                                                                  |
|                       | 3 NAT Gateways (one per AZ)                                                                            | Outbound-only internet for the application tier (package installation)                             |
|                       | Private app subnets                                                                                    | EC2 application instances; no public IPs                                                           |
|                       | Private cache subnets + ElastiCache subnet group                                                       | Place Redis nodes with no internet route                                                           |
|                       | Private data subnets + DB subnet group                                                                 | Place the Aurora cluster with no internet route                                                    |
| 🚦 **Load balancing** | Application Load Balancer (internet-facing), listeners 80 and 443, target group                        | TLS termination, HTTP to HTTPS redirect and health-checked traffic distribution                    |
| 💻 **Compute**        | 2 EC2 instances (Amazon Linux 2023)                                                                    | Application tier; one writer client and one reader client for Redis                                |
| ⚡ **Cache**          | ElastiCache replication group                                                                          | Redis cluster: 3 shards x (1 primary + 2 replicas), Multi-AZ, automatic failover                   |
| 💾 **Data**           | Aurora PostgreSQL cluster (1 writer + 2 readers, one per AZ)                                           | System of record; read on cache misses                                                             |
| 📦 **Storage**        | S3 artifact bucket                                                                                     | Holds the Spring Boot application JAR                                                              |
| 🔐 **Security**       | Security groups: `alb-sg`, `ec2-app-sg`, `redis-sg`, `aurora-sg`, `rotation-sg`, `vpce-sg`             | Stateful, security-group-to-security-group access control                                          |
|                       | Network ACLs                                                                                           | Additional stateless layer per subnet tier                                                         |
|                       | KMS customer-managed key                                                                               | Encrypts cache data, Aurora storage, CloudWatch log groups and secrets                             |
|                       | Secrets Manager secrets                                                                                | Redis AUTH token and the Aurora master credentials (generated by Terraform, rotated every 30 days) |
|                       | IAM role and instance profile                                                                          | Least-privilege access for the EC2 instances                                                       |
| 🧰 **Platform**       | VPC endpoints: SSM, SSM Messages, EC2 Messages, Secrets Manager, CloudWatch Logs; S3 gateway endpoint  | Private connectivity to AWS APIs and S3                                                            |
|                       | SSM Parameter Store                                                                                    | Publishes the Redis and database endpoints to applications                                         |
|                       | AWS Systems Manager Session Manager                                                                    | Shell access and database port forwarding with no bastion host and no SSH                          |
| 📊 **Observability**  | CloudWatch log groups (Redis, application, Aurora), alarms (Redis, Aurora, ALB), SNS topic, CloudTrail | Logs, enhanced monitoring, health alerts and notifications, API audit                              |
| 🚚 **Delivery**       | GitHub, GitHub Actions, IAM OIDC provider                                                              | Plan and apply Terraform without long-lived AWS keys                                               |

### 🌐 Network plan

| Tier        | AZ-a           | AZ-b           | AZ-c           | Internet path          |
|-------------|----------------|----------------|----------------|------------------------|
| Public      | `10.0.1.0/24`  | `10.0.2.0/24`  | `10.0.3.0/24`  | Internet Gateway       |
| Application | `10.0.11.0/24` | `10.0.12.0/24` | `10.0.13.0/24` | Outbound only, via NAT |
| Data        | `10.0.21.0/24` | `10.0.22.0/24` | `10.0.23.0/24` | None                   |
| Cache       | `10.0.31.0/24` | `10.0.32.0/24` | `10.0.33.0/24` | None                   |

### 🔄 Traffic and operational flows

📨 **Request flow (data plane)**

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

📦 **Deployment artifact flow:** an EC2 instance downloads the application JAR from the S3 artifact bucket through the S3
gateway endpoint, using the read-only permission of its instance profile.

🔧 **Administration flow:** operators use Session Manager for shell access, and SSM port forwarding to reach the Aurora
writer endpoint.

📡 **Observability flow:** logs go to KMS-encrypted CloudWatch log groups, metrics feed alarms that publish to SNS, and
CloudTrail audits API activity.

---

## 🏁 Getting Started

### 📋 Prerequisites

* Terraform >= 1.14
* An AWS account with appropriate permissions
* AWS CLI installed and configured
* A validated ACM certificate in the target region for the ALB HTTPS listener
* AWS CloudTrail enabled at the account level
* An encrypted, versioned S3 bucket for remote Terraform state
* JDK 21+ and Maven 3.6+
* Git and a GitHub repository (used by GitHub Actions)
* Basic understanding of Redis concepts

### 🧰 Provision the infrastructure

```bash
cd elasticache-redis-cluster/terraform
terraform init
terraform fmt -recursive
terraform validate
terraform plan -var-file="terraform.tfvars" -out=tfplan
terraform apply tfplan
```

![1-Outputs.png](Screenshot%20verification/1-Outputs.png)

**Migrating to a remote backend**

1. Add or activate the backend configuration in `terraform/backend.tf`.
2. Re-initialize to migrate the state: `terraform init -migrate-state`.

---

## 🔍 Objectives in Detail

### 🔴 O1 — Highly available, encrypted Redis cluster

Applications must connect to the **configuration endpoint**, not a primary endpoint.

🔎 **Verification:** in the AWS Management Console, I navigated to ElastiCache → Redis clusters and selected the cluster
created by Terraform. The image below lists some of its properties.

![4-ElastiCache Redis 1.png](Screenshot%20verification/4-ElastiCache%20Redis%201.png)

Scrolling down, I saw the individual cache nodes.

![4-ElastiCache Redis 2.png](Screenshot%20verification/4-ElastiCache%20Redis%202.png)

### 💻 O2 — Write to and read from the cluster on EC2

Two Amazon Linux 2023 instances in different Availability Zones act as Redis clients: a **writer** and a **reader**.

![2-EC2 Instances.png](Screenshot%20verification/2-EC2%20Instances.png)

📤 **Write with Python.** I connected to `elasticache-redis-dev-writer` through Session Manager. This works because the
instance has the required AWS managed policy and security group rule. In `/opt/app`, `ls` showed the `write_cache.py`
file generated by user data. I ran `python3 write_cache.py`, which prompted me for a city name.

![6-Python test write cache.png](Screenshot%20verification/6-Python%20test%20write%20cache.png)

📥 **Read with Python.** I connected to `elasticache-redis-dev-reader` the same way, went to `/opt/app` and ran
`python3 read_cache.py`. It connected to the cluster and printed the value written by the other instance.

![7-Python test read cache.png](Screenshot%20verification/7-Python%20test%20read%20cache.png)

You can repeat these steps with different values.

### 🔐 O3 — Private and least-privilege access

* **Network isolation:** the application, cache and data tiers are private; the cache and data tiers have no internet
  route.
* **Security groups:** rules reference other security groups, so Redis accepts traffic from the application tier rather
  than from open CIDR ranges. Network ACLs add a second layer.
* **No SSH:** shell access is through Session Manager only, and IMDSv2 is required on the instances.
* **Private AWS access:** VPC endpoints serve SSM, Secrets Manager and CloudWatch Logs, and a gateway endpoint serves
  S3.
* **Configuration:** the Redis endpoint and port are stored in SSM Parameter Store, so they are not hardcoded. The
  instance role grants access to read them.
* **Secrets:** the Redis `auth_token` and the database credentials are read from Secrets Manager through the instance
  role. The database password is rotated every 30 days.

The application files contain no sensitive values such as the ElastiCache endpoint or `auth_token`.

🧪 **Isolation test:** from a host outside `ec2-app-sg`, `nc -zv <redis-endpoint> 6379` should time out.

### 🤖 O4 — Terraform and a reviewed CI/CD pipeline

Every change follows the same path: **commit and push → GitHub → GitHub Actions → AWS**. The workflows authenticate to
AWS through the GitHub OIDC identity provider, so no long-lived access keys are stored in GitHub.

| Workflow            | Purpose                                                                                             |
|:--------------------|:----------------------------------------------------------------------------------------------------|
| `checkov.yml`       | Scans the Terraform code with Checkov for misconfigurations, on the repository and on pull requests |
| `deploy_infra.yml`  | Provisions the infrastructure with Terraform                                                        |
| `deploy_java.yml`   | Builds the Spring Boot JAR, uploads it to S3 and deploys it to EC2                                  |
| `deploy_python.yml` | Builds the Python script, uploads it to S3 and deploys it to EC2                                    |

✅ **Success check:** running `terraform plan` after apply should report no changes.

### 📊 O5 — Observability

* **Logs:** Redis slow log and engine log, application logs and Aurora PostgreSQL logs go to CloudWatch Logs.
* **Alarms:** CloudWatch alarms watch Redis, Aurora and ALB health.
* **Notifications:** alarms publish to an SNS topic.
* **Audit:** CloudTrail records API activity.

🧪 **Alert test:** use `aws cloudwatch set-alarm-state` on one Redis, one Aurora and one ALB alarm, and confirm that each
sends an SNS notification.

### 🌐 O6 — ALB, Aurora and S3

* **ALB:** the single public entry point. HTTP redirects to HTTPS, with TLS 1.2/1.3.
* **Aurora PostgreSQL:** 1 writer and 2 readers across 3 AZs, read on cache misses.
* **S3:** a private bucket that holds the application JAR, reached through the gateway endpoint.

#### 🧪 API testing with Postman or curl

| Method | Path                            | Description                                              |
|--------|---------------------------------|----------------------------------------------------------|
| GET    | `/health`                       | ALB health check (shallow, always 200)                   |
| GET    | `/health/dependencies`          | Redis + Aurora check (200 / 503)                         |
| POST   | `/persons`                      | Create. `personId` optional (next free id is used)       |
| GET    | `/persons/{id}`                 | Read via cache. Header `X-Cache: HIT` or `MISS`          |
| GET    | `/persons?city=&page=0&size=20` | List straight from the database (`X-Total-Count` header) |
| PUT    | `/persons/{id}`                 | Update (database + cache refresh)                        |
| DELETE | `/persons/{id}`                 | Delete (database + cache evict)                          |
| GET    | `/lab/persons/count?city=`      | Java version of the Python "Lab 2" timing demo           |

```
# list: should return the 100 seeded rows' first page
curl -i "http://<alb-dns>/persons?size=101"

# create: id is generated; expect 201, personId 101, and a Location header
curl -i -X POST http://<alb-dns>/persons \
  -H "Content-Type: application/json" \
  -d '{"fullName":"Test User","city":"Quebec"}'

# read twice: first X-Cache: MISS, then X-Cache: HIT (if create cached it, the first may already be HIT)
curl -i http://<alb-dns>/persons/101
```

> You will see that the files do not contain any sensitive values, such as the ElastiCache endpoint or the auth_token.
> Access to those is managed via the IAM role attached to the Amazon EC2 instance.

If the certificate does not match the ALB DNS name, use the domain covered by the certificate, or add `-k` for testing
only.

---

## ✅ Best Practices

⚡ **Caching**

* Cache frequently accessed data, not everything
* Use TTLs and evict stale entries
* Avoid very large objects
* Use the Spring Cache abstraction, and `RedisTemplate` for advanced operations
* Monitor the hit ratio

🔐 **Security**

* Keep Redis private
* Enable encryption at rest and in transit
* Keep endpoints in Parameter Store and secrets in Secrets Manager
* Consider Redis RBAC or IAM authentication (Redis 7.0+) as a future improvement over the shared AUTH token
* Protect the Terraform state, which contains the AUTH token and database password

🔧 **Operations**

* Use replication for high availability and CloudWatch alarms for monitoring
* Scale vertically (node type), horizontally (shards) or with read replicas
* Take manual snapshots when needed and practise restoring from them

### 🆚 Redis vs RDS

| Feature          | Redis        | RDS          |
|------------------|--------------|--------------|
| **Storage**      | Memory       | Disk         |
| **Speed**        | Microseconds | Milliseconds |
| **Persistence**  | Optional     | Yes          |
| **Transactions** | Limited      | Full         |
| **Best For**     | Cache        | Database     |

---

## 💰 Cost Optimization

1. **Right-size nodes:** start small and scale with actual usage.
2. **Shrink development:** use fewer shards and replicas, one Aurora reader and one NAT Gateway.
3. **Use Reserved Nodes:** save up to 55% with 1 or 3-year reservations.
4. **Optimize data structures:** use hashes for objects instead of many string keys.
5. **Set TTLs:** prevent unbounded memory growth.
6. **Monitor usage:** scale down during off-peak hours if possible.

---

## 🧹 Cleanup

🚨 This destroys all resources:

```bash
terraform destroy -var-file="terraform_dev.tfvars" -auto-approve
```

---

## 📝 Summary

This project creates an ElastiCache for Redis cluster and the EC2, ALB, Aurora and S3 tiers around it using Terraform.

💡 **Key takeaways:**

* Always enable encryption and use strong authentication
* Configure Multi-AZ for high availability
* Set up CloudWatch alarms for proactive monitoring
* Choose instance types and scaling strategies that match the workload
* Back up regularly for recovery

For advanced configurations, refer to the AWS ElastiCache documentation and consider working with AWS Support for
production deployments.
