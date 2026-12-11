###########################################
## SSM PARAMETER STORE
###########################################

resource "aws_ssm_parameter" "redis_endpoint" {
  name   = "${var.data_local_ssm_prefix}/redis/endpoint"
  type   = "String"
  key_id = var.kms_key_id
  value  = var.redis_configuration_endpoint_address # cluster mode: configuration endpoint
}

resource "aws_ssm_parameter" "redis_port" {
  name   = "${var.data_local_ssm_prefix}/redis/port"
  type   = "String"
  key_id = var.kms_key_id
  value  = tostring(var.redis_port)
}

resource "aws_ssm_parameter" "db_writer_endpoint" {
  name   = "${var.data_local_ssm_prefix}/db/writer-endpoint"
  type   = "String"
  key_id = var.kms_key_id
  value  = var.aurora_writer_endpoint
}

resource "aws_ssm_parameter" "db_reader_endpoint" {
  name   = "${var.data_local_ssm_prefix}/db/reader-endpoint"
  type   = "String"
  key_id = var.kms_key_id
  value  = var.aurora_reader_endpoint
}
