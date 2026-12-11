#########################################################
## ALB
#########################################################

module "alb" {
  source                            = "./modules/alb"
  common_tags                       = local.common_tags
  naming_prefix                     = local.naming_prefix
  alb_security_group_id             = module.sg.alb_security_group_id
  current_account_id                = data.aws_caller_identity.current.account_id
  data_elb_service_account_main_arn = data.aws_elb_service_account.main.arn
  environment                       = var.environment
  instance_app                      = module.ec2.app_instance_ids
  public_subnet_ids                 = module.vpc.public_subnet_ids
  vpc_id                            = module.vpc.vpc_id
  alb_access_logs_enabled           = var.alb_access_logs_enabled
  app_port                          = var.app_port
  health_check_path                 = var.health_check_path
  log_retention_days                = var.log_retention_days
  acm_certificate_arn               = var.acm_certificate_arn
}

#########################################################
## AURORA
#########################################################

module "aurora" {
  source                           = "./modules/aurora"
  common_tags                      = local.common_tags
  naming_prefix                    = local.naming_prefix
  aurora_security_group_id         = module.sg.aurora_security_group_id
  data_azs_name                    = data.aws_availability_zones.available.names
  db_subnet_group_name             = module.vpc.db_subnet_group_name
  environment                      = var.environment
  kms_key_arn                      = module.kms.kms_key_arn
  log_group_aurora_postgresql      = module.cloudwatch.log_group_aurora_postgresql_name
  random_password_db_master_result = module.secrets.random_password_db_master_result
  apply_immediately                = var.apply_immediately
  aurora_engine_version            = var.aurora_engine_version
  aurora_instance_class            = var.aurora_instance_class
  aurora_reader_count              = var.aurora_reader_count
  database_name                    = var.database_name
  master_username                  = var.master_username
}

#########################################################
## CLOUDWATCH
#########################################################

module "cloudwatch" {
  source                              = "./modules/cloudwatch"
  common_tags                         = local.common_tags
  naming_prefix                       = local.naming_prefix
  alerts_topic_arn                    = module.sns.alerts_topic_arn
  aurora_instance_ids_planned         = module.aurora.aurora_instance_ids_planned
  data_local_log_group_app            = local.log_group_app
  data_local_log_group_aurora         = local.log_group_aurora
  data_local_log_group_engine         = local.log_group_engine
  data_local_log_group_flow           = local.log_group_flow
  data_local_log_group_slow           = local.log_group_slow
  elasticache_replication_group_redis = module.elasticache.redis_replication_group_id
  kms_key_arn                         = module.kms.kms_key_arn
  lb_app_arn_suffix                   = module.alb.lb_app_arn_suffix
  lb_target_group_app_arn_suffix      = module.alb.lb_target_group_app_arn_suffix
  rds_cluster_instance_aurora         = module.aurora.aurora_instance_ids
  log_retention_days                  = var.log_retention_days
  num_node_groups                     = var.num_node_groups
  replicas_per_node_group             = var.replicas_per_node_group
}

#########################################################
## EC2
#########################################################

module "ec2" {
  source                                = "./modules/ec2"
  common_tags                           = local.common_tags
  naming_prefix                         = local.naming_prefix
  app_instance_profile_name             = module.iam.app_instance_profile_name
  app_nat_route_ids                     = module.vpc.app_nat_route_ids
  app_security_group_id                 = module.sg.app_security_group_id
  app_subnet_ids                        = module.vpc.app_subnet_ids
  iam_role_policy_attachment_app_access = module.iam.app_access_policy_attachment_id
  interface_endpoint_ids                = module.endpoint.interface_endpoint_ids
  s3_endpoint_id                        = module.endpoint.s3_endpoint_id
  ssm_db_writer_endpoint_parameter_name = module.ssm_parameter.ssm_db_writer_endpoint_parameter_name
  ssm_redis_endpoint_parameter_name     = module.ssm_parameter.ssm_redis_endpoint_parameter_name
  app_instance_type                     = var.app_instance_type
  jar_artifacts_bucket                  = module.s3.jar_artifacts_bucket
  log_group_app_name                    = module.cloudwatch.log_group_app_name
  primary_region                        = var.primary_region
  redis_auth_token_secret_name          = module.elasticache.redis_auth_token_secret_name
  ssm_redis_port_parameter_name         = module.ssm_parameter.ssm_redis_port_parameter_name
}

#########################################################
## ELASTICACHE REDIS
#########################################################

module "elasticache" {
  source                        = "./modules/elasticache"
  common_tags                   = local.common_tags
  naming_prefix                 = local.naming_prefix
  elasticache_subnet_group_name = module.vpc.elasticache_subnet_group_name
  environment                   = var.environment
  kms_key_arn                   = module.kms.kms_key_arn
  log_group_engine_name         = module.cloudwatch.log_group_engine_name
  log_group_slow_name           = module.cloudwatch.log_group_slow_name
  redis_security_group_id       = module.sg.redis_security_group_id
  apply_immediately             = var.apply_immediately
  engine_version                = var.engine_version
  node_type                     = var.node_type
  num_node_groups               = var.num_node_groups
  redis_snapshot_retention_days = var.redis_snapshot_retention_days
  replicas_per_node_group       = var.replicas_per_node_group
}

#########################################################
## VPC ENDPOINTS
#########################################################

module "endpoint" {
  source                          = "./modules/endpoint"
  common_tags                     = local.common_tags
  naming_prefix                   = local.naming_prefix
  app_role_arn                    = module.iam.app_role_arn
  app_route_table_ids             = module.vpc.app_route_table_ids
  app_subnet_ids                  = module.vpc.app_subnet_ids
  jar_artifacts_bucket_arn        = module.s3.jar_artifacts_bucket_arn
  primary_region                  = var.primary_region
  vpc_id                          = module.vpc.vpc_id
  vpce_security_group_id          = module.sg.vpce_security_group_id
  s3_endpoint_extra_resource_arns = var.s3_endpoint_extra_resource_arns
}

#########################################################
## IAM
#########################################################

module "iam" {
  source                               = "./modules/iam"
  common_tags                          = local.common_tags
  naming_prefix                        = local.naming_prefix
  current_account_id                   = data.aws_caller_identity.current.account_id
  db_credentials_secret_arn            = module.secrets.db_credentials_secret_arn
  github_org                           = var.github_org
  github_repo                          = var.github_repo
  jar_artifacts_bucket_arn             = module.s3.jar_artifacts_bucket_arn
  kms_key_arn                          = module.kms.kms_key_arn
  log_group_app_arn                    = module.cloudwatch.log_group_app_arn
  primary_region                       = var.primary_region
  redis_auth_token_secret_arn          = module.elasticache.redis_auth_token_secret_arn
  ssm_db_reader_endpoint_parameter_arn = module.ssm_parameter.ssm_db_reader_endpoint_parameter_arn
  ssm_db_writer_endpoint_parameter_arn = module.ssm_parameter.ssm_db_writer_endpoint_parameter_arn
  ssm_redis_endpoint_parameter_arn     = module.ssm_parameter.ssm_redis_endpoint_parameter_arn
  ssm_redis_port_parameter_arn         = module.ssm_parameter.ssm_redis_port_parameter_arn
  current_partition                    = data.aws_partition.current.partition
}

#########################################################
## KMS
#########################################################

module "kms" {
  source               = "./modules/kms"
  common_tags          = local.common_tags
  naming_prefix        = local.naming_prefix
  current_account_id   = data.aws_caller_identity.current.account_id
  primary_region       = var.primary_region
  log_group_engine_arn = local.log_group_engine_arn
  log_group_slow_arn   = local.log_group_slow_arn
}

#########################################################
## NACLs
#########################################################

module "nacls" {
  source         = "./modules/nacls"
  common_tags    = local.common_tags
  naming_prefix  = local.naming_prefix
  app_subnet_ids = module.vpc.app_subnet_ids
  vpc_id         = module.vpc.vpc_id
  app_port       = var.app_port
  vpc_cidr       = var.vpc_cidr
}

#########################################################
## S3
#########################################################

module "s3" {
  source               = "./modules/s3"
  common_tags          = local.common_tags
  naming_prefix        = local.naming_prefix
  environment          = var.environment
  iam_role_ec2_app_arn = module.iam.app_role_arn
  jar_bucket_name      = var.jar_bucket_name
  kms_key_arn          = module.kms.kms_key_arn
  jar_local_path       = var.jar_local_path
  jar_object_key       = var.jar_object_key
}

#########################################################
## SECRETS MANAGER
#########################################################

module "secrets" {
  source          = "./modules/secrets"
  common_tags     = local.common_tags
  naming_prefix   = local.naming_prefix
  aurora_endpoint = module.aurora.aurora_writer_endpoint
  aurora_port     = module.aurora.aurora_port
  db_name         = module.aurora.aurora_database_name
  environment     = var.environment
  kms_key_arn     = module.kms.kms_key_arn
  master_username = module.aurora.aurora_master_username
}

#########################################################
## SECURITY GROUPS
#########################################################

module "sg" {
  source                     = "./modules/sg"
  common_tags                = local.common_tags
  naming_prefix              = local.naming_prefix
  data_prefix_list_s3_id     = data.aws_prefix_list.s3.id
  vpc_id                     = module.vpc.vpc_id
  alb_ingress_cidrs          = var.alb_ingress_cidrs
  allowed_security_group_ids = var.allowed_security_group_ids
  app_port                   = var.app_port
}

#########################################################
## SNS
#########################################################

module "sns" {
  source                = "./modules/sns"
  common_tags           = local.common_tags
  naming_prefix         = local.naming_prefix
  current_account_id    = data.aws_caller_identity.current.account_id
  kms_key_arn           = module.kms.kms_key_arn
  alarm_email_addresses = var.alarm_email_addresses
}

#########################################################
## SYSTEMS MANAGER PARAMETER STORE
#########################################################

module "ssm_parameter" {
  source                               = "./modules/ssm_parameter"
  common_tags                          = local.common_tags
  naming_prefix                        = local.naming_prefix
  aurora_reader_endpoint               = module.aurora.aurora_reader_endpoint
  aurora_writer_endpoint               = module.aurora.aurora_writer_endpoint
  data_local_ssm_prefix                = local.ssm_prefix
  redis_configuration_endpoint_address = module.elasticache.redis_configuration_endpoint_address
  redis_port                           = module.elasticache.redis_port
  kms_key_id                           = module.kms.kms_key_id
}

#########################################################
## VPC
#########################################################

module "vpc" {
  source                        = "./modules/vpc"
  common_tags                   = local.common_tags
  naming_prefix                 = local.naming_prefix
  cloudwatch_log_group_flow_arn = module.cloudwatch.log_group_flow_arn
  current_account_id            = data.aws_caller_identity.current.account_id
  data_azs_name                 = data.aws_availability_zones.available.names
  single_nat_gateway            = var.single_nat_gateway
  vpc_cidr                      = var.vpc_cidr
}
