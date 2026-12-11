# Amazon ElastiCache for Redis Cluster, EC2 Application Tier, ALB and Aurora PostgreSQL (Terraform)

In this project, I focus only on how to provision an Amazon ElastiCache for the Redis cluster.

### Deploy

```bash
$ cd elasticache-redis-ec2/terraform
$ terraform init
$ terraform fmt -recursive
$ terraform validate
$ terraform plan -var-file="terraform_dev.tfvars" -no-color -out=TFplan.JSON
$ terraform apply -var-file="terraform_dev.tfvars" -auto-approve
```

### Cleanup

***

To destroy all resources, run ```terraform destroy -var-file="terraform_dev.tfvars" -auto-approve```
