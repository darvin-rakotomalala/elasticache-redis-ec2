# Amazon ElastiCache for Redis + EC2 + ALB + Aurora PostgreSQL (Terraform)

### The Business Problem

---

### The Challenge

---

## Architecture Overview

### Core Components

### Traffic Flow

---

## Implementation

### Prerequisites

Before starting, make sure you have:

* Terraform >= 1.14
* An AWS account with appropriate permissions
* A VPC with at least two subnets in different Availability Zones
* AWS CLI installed and configured
* Basic understanding of Redis concepts
* Java Development Kit (JDK 21+) and Maven 3.6+
* Git installed
* A GitHub repository for the project (used by GitHub Actions)

### Step 1 — Provision the infrastructure

Run the following commands from the root Terraform directory:

```bash
cd elasticache-redis-cluster/terraform
$ terraform init
$ terraform fmt -recursive
$ terraform validate
$ terraform plan -var-file="terraform.tfvars" -no-color -out=TFplan.JSON
$ terraform apply -auto-approve
```

![1-Outputs.png](Screenshot%20verification/1-Outputs.png)

**Migrating to a remote backend**

1. Add or activate the backend configuration in `terraform/backend.tf`.
2. Re-initialize to migrate the state: `terraform init -migrate-state`.

### Step 2 — Deployment workflows (GitHub Actions)

Every change follows the same path: **commit and push → GitHub → GitHub Actions → AWS**. The workflows authenticate to
AWS through the GitHub OIDC identity provider, so no long-lived access keys are stored in GitHub.

| Workflow            | Purpose                                                                                                             |
|:--------------------|:--------------------------------------------------------------------------------------------------------------------|
| `checkov.yml`       | Automated security scanning with Checkov to detect Terraform misconfigurations at repository and pull-request level |
| `deploy_infra.yml`  | Terraform workflow that provisions the infrastructure                                                               |
| `deploy_java.yml`   | Builds the Spring Boot JAR, uploads it to S3 and deploys it to EC2                                                  |
| `deploy_python.yml` | Builds the Python script, uploads it to S3 and deploys it to EC2                                                    |

---

## Verification and Testing

To verify, on the AWS Management Console, I navigated to ElastiCache → Redis clusters and selected the ElastiCache
cluster that I created using the Terraform code. The below image lists some of the properties of the cluster.

        SCREENSHOT

Scrolling down, I saw the individual cache nodes, too.

        SCREENSHOT

**Amazon EC2 instance created**

        SCREENSHOT

**Log into an Amazon EC2 instance and write into the ElastiCache cluster using Python**

I selected the Amazon EC2 instance named `elasticache-redis-dev-writer` and connect via Session Manager. I could log
into the
Amazon EC2 instance since I had the correct AWS-managed policy and appropriate security group rule attached to the
Amazon EC2 instance.
After logging in, I navigated to the `/opt/app` folder and ran the `ls` command. I could see the user data generated
`write_cache.py` file. I ran `python3 write_cache.py`, which prompted me to enter a City name.

        SCREENSHOT

**Log into another Amazon EC2 instance and read from the ElastiCache cluster using Python**

I repeated the same steps on the other Amazon EC2 instances – `elasticache-redis-dev-reader` and logged in via Session
Manager.
Then, I navigated to the `/opt/app` folder and ran the Python file `python3 read_cache.py`. And the correct value was
printed.
As part of the execution, the Python script connected to the ElastiCache cluster and read the value the other Python
script wrote.

        SCREENSHOT

You can iterate through Steps multiple times with different values. And that brings us to the end of this note.

### API testing with Postman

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
curl -i "http://<alb-dns>/persons?size=5"

# create: id is generated; expect 201, personId 101, and a Location header
curl -i -X POST http://<alb-dns>/persons \
  -H "Content-Type: application/json" \
  -d '{"fullName":"Test User","city":"Quebec"}'

# create with an id: expect 400
curl -i -X POST http://<alb-dns>/persons \
  -H "Content-Type: application/json" \
  -d '{"personId":5,"fullName":"Nope"}'

# read twice: first X-Cache: MISS, then X-Cache: HIT (if create cached it, the first may already be HIT)
curl -i http://<alb-dns>/persons/101
```

> You will see that the files do not contain any sensitive values, such as the ElastiCache endpoint or the auth_token.
> Access to those is managed via the IAM role attached to the Amazon EC2 instance.

### Cleanup

To destroy all resources:

```bash
terraform destroy -var-file="terraform_dev.tfvars" -auto-approve
```

---

## Best Practices

* Cache frequently accessed data
* Never cache everything
* Use TTL
* Evict stale cache
* Monitor hit ratio
* Keep Redis private
* Enable encryption
* Use Spring Cache abstraction
* Use RedisTemplate for advanced operations
* Use replication for HA
* Avoid very large objects
* Use CloudWatch alarms

---

# Redis vs RDS

        TAB

---

## Security Best Practices

***

1. Store the ElastiCache endpoint and port number as parameters in the AWS Systems Manager Parameter Store.
   Any application using the ElastiCache cluster will access it on the endpoint and the port number. Hence, the
   application would require those values. Although you can embed values in the application, an alternate approach is to
   store these as encrypted values in the Systems Manager Parameter Store as parameters and provide permissions to the
   application to fetch and decrypt them from there. That way, hardcoding the values is not required, and the
   application stays clear of confidential data.
2. Create an IAM policy to access the ElastiCache cluster endpoint and port number from the Systems Manager Parameter
   Store. After storing the endpoint and port number as Systems Manager parameters, I created an IAM policy that allows
   access to those. An application would require the same IAM policy to be attached to the role it assumes to
   communicate with t e Systems Manager parameters. After attaching the IAM policy, the application can communicate with
   the Systems Manager parameters and get the values of the ElastiCache endpoint and the port number.
3. Create an IAM policy to access the ElastiCache cluster `auth_token` from AWS Secrets Manager secret. An application
   would require access to the ElastiCache `auth_token` to communicate with the cache cluster. An `auth_token` is
   sensitive data, so it should not be stored inside an application. Then, create an IAM policy to access the Secrets
   Manager secret. This IAM policy must also be attached to the IAM role that an application would assume to communicate
   with the ElastiCache cluster.
1. **Enable Encryption** - Always enable both at-rest and in-transit encryption.
2. **Use IAM Authentication (Redis 7.0+)**
3. **VPC Endpoints for API Access** - Use VPC endpoints for secure, private connectivity to the ElastiCache API.
   Application traffic to Redis uses the cache endpoints in your VPC.
4. **Scaling Your Cluster**
    - Vertical Scaling (Change Node Type)
    - Horizontal Scaling (Add Shards - Cluster Mode Enabled)
    - Add Read Replicas
5. **Backup and Recovery**
    - Manual Snapshot
    - Restore from Snapshot

---

## Cost Optimization Tips

***

1. **Right-size your nodes**: Start with smaller instances and scale up based on actual usage
2. **Use Reserved Nodes**: Save up to 55% with 1 or 3-year reservations
3. **Optimize data structures**: Use hashes for objects instead of many string keys
4. **Set appropriate TTLs**: Prevent unbounded memory growth
5. **Monitor usage patterns**: Scale down during off-peak hours if possible

---

## Summary

***

In this project, we’ve learned How to Create an Amazon ElastiCache for Redis cluster and Amazon EC2 instances to access
the cluster using Terraform. AWS ElastiCache for Redis provides a robust, fully managed Redis solution that handles the
operational complexity of running Redis at scale with proper security, monitoring, and scalability configurations.

**Key takeaways:**

* Always enable encryption and use strong authentication
* Configure Multi-AZ for high availability
* Set up CloudWatch alarms for proactive monitoring
* Use appropriate instance types and scaling strategies
* Implement regular backup schedules for disaster recovery

For more advanced configurations and use cases, refer to the AWS ElastiCache documentation and consider working with AWS
support for production deployments.
