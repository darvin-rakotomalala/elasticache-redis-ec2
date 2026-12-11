###########################################
## AURORA
###########################################

locals {
  aurora_instance_ids = [for i in range(1 + var.aurora_reader_count) : "${var.naming_prefix}-aurora-${i + 1}"]
}

resource "aws_rds_cluster_parameter_group" "aurora" {
  name   = "${var.naming_prefix}-aurora-pg"
  family = "aurora-postgresql${split(".", var.aurora_engine_version)[0]}"

  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }
}

resource "aws_rds_cluster" "aurora" {
  cluster_identifier = "${var.naming_prefix}-aurora"
  engine             = "aurora-postgresql"
  engine_version     = var.aurora_engine_version

  # Database / auth
  database_name   = var.database_name
  master_username = var.master_username
  master_password = var.random_password_db_master_result

  db_subnet_group_name            = var.db_subnet_group_name
  vpc_security_group_ids          = [var.aurora_security_group_id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.aurora.name

  storage_encrypted = true
  kms_key_id        = var.kms_key_arn
  # iam_database_authentication_enabled = true # hardening: allows token-based DB logins in addition to the secret

  backup_retention_period      = 30
  preferred_backup_window      = "03:00-04:00"
  preferred_maintenance_window = "sun:04:00-sun:05:00"
  copy_tags_to_snapshot        = true
  apply_immediately            = var.apply_immediately

  enabled_cloudwatch_logs_exports = ["postgresql"]

  deletion_protection       = var.environment == "prod"
  skip_final_snapshot       = var.environment != "prod"
  final_snapshot_identifier = var.environment == "prod" ? "${var.naming_prefix}-aurora-final" : null

  depends_on = [var.log_group_aurora_postgresql]

  /*
  # The rotation function changes the password after creation; Terraform must not reset it.
  lifecycle {
    ignore_changes = [master_password]
  }
  */
}

data "aws_iam_policy_document" "rds_monitoring_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["monitoring.rds.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "rds_monitoring" {
  name               = "${var.naming_prefix}-rds-enhanced-monitoring"
  assume_role_policy = data.aws_iam_policy_document.rds_monitoring_assume.json
}

resource "aws_iam_role_policy_attachment" "rds_monitoring" {
  role       = aws_iam_role.rds_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

locals {
  azs = slice(var.data_azs_name, 0, 3)
}

# The first instance starts as the writer; after a failover any instance can be the writer.
resource "aws_rds_cluster_instance" "aurora" {
  count = length(local.aurora_instance_ids)

  identifier         = local.aurora_instance_ids[count.index]
  cluster_identifier = aws_rds_cluster.aurora.id
  engine             = aws_rds_cluster.aurora.engine
  engine_version     = aws_rds_cluster.aurora.engine_version
  instance_class     = var.aurora_instance_class
  availability_zone  = local.azs[count.index % length(local.azs)]
  promotion_tier     = count.index
  apply_immediately  = var.apply_immediately

  publicly_accessible                   = false
  auto_minor_version_upgrade            = true
  monitoring_interval                   = 60
  monitoring_role_arn                   = aws_iam_role.rds_monitoring.arn
  performance_insights_enabled          = true
  performance_insights_kms_key_id       = var.kms_key_arn
  performance_insights_retention_period = 7

  depends_on = [aws_iam_role_policy_attachment.rds_monitoring]
}
