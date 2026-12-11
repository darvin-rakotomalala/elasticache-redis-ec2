# ─── Adjust as you need for your environment ────────────────────────────────────
primary_region                  = "us-east-1"
environment                     = "dev"
project_name                    = "elasticache-redis"
team_name                       = "training"
cost_center                     = "engineering"
compliance                      = "internal"
github_org                      = "darvin-rakotomalala"
github_repo                     = "elasticache-redis-ec2"
bucket_name                     = "ce-dev-terraform-state-69127"
jar_bucket_name                 = "ce-dev-springboot-jar-bucket-69127"
jar_local_path                  = "elasticache-backend.jar"
jar_object_key                  = "elasticache-backend.jar"
vpc_cidr                        = "10.0.0.0/16"
single_nat_gateway              = true
alb_ingress_cidrs               = ["0.0.0.0/0"]
app_port                        = 8080
allowed_security_group_ids      = []
s3_endpoint_extra_resource_arns = []
engine_version                  = "7.1"
# Redis: 1 shard x (1 primary + 1 replica)
node_type                     = "cache.t4g.small"
num_node_groups               = 1
replicas_per_node_group       = 1
redis_snapshot_retention_days = 7
# Aurora: writer + 1 reader on a small class
aurora_engine_version   = "17"
aurora_instance_class   = "db.r7g.large"
aurora_reader_count     = 1
database_name           = "appdb"
master_username         = "dbadmin"
apply_immediately       = false
alb_access_logs_enabled = true
alarm_email_addresses   = ["darvintojo@gmail.com"]
app_instance_type       = "t3.large"
log_retention_days      = 30
health_check_path       = "/health"
acm_certificate_arn     = ""
