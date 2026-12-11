#######################################################
# IAM POLICY - APPLICATION TIER
#######################################################

# One least-privilege policy for the application tier. Redis data access is controlled by the network
# and the AUTH token, Aurora data access by the network and the database credentials - not by IAM.

locals {
  ssm_connection_parameter_arns = [
    var.ssm_redis_endpoint_parameter_arn,
    var.ssm_redis_port_parameter_arn,
    var.ssm_db_writer_endpoint_parameter_arn,
    var.ssm_db_reader_endpoint_parameter_arn,
  ]

  connection_secret_arns = [
    var.redis_auth_token_secret_arn,
    var.db_credentials_secret_arn,
  ]
}

data "aws_iam_policy_document" "app_access" {
  statement {
    sid       = "ReadConnectionParameters"
    effect    = "Allow"
    actions   = ["ssm:GetParameter", "ssm:GetParameters"]
    resources = local.ssm_connection_parameter_arns
  }

  statement {
    sid       = "ReadSecrets"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = local.connection_secret_arns
  }

  # kms:Decrypt is scoped to calls made on our behalf by Secrets Manager (connection secrets)
  # and S3 (SSE-KMS encrypted JAR artifacts), so the role cannot use the key to decrypt
  # arbitrary ciphertext directly.
  statement {
    sid       = "DecryptSecretsAndArtifactsViaService"
    effect    = "Allow"
    actions   = ["kms:Decrypt"]
    resources = [var.kms_key_arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values = [
        "secretsmanager.${var.primary_region}.amazonaws.com",
        "s3.${var.primary_region}.amazonaws.com",
      ]
    }
  }

  statement {
    sid       = "ReadArtifacts"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${var.jar_artifacts_bucket_arn}/*"]
  }

  statement {
    sid       = "WriteAppLogs"
    effect    = "Allow"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = ["${var.log_group_app_arn}:*"]
  }
}

resource "aws_iam_policy" "app_access" {
  name        = "${var.naming_prefix}-app-access"
  path        = "/"
  description = "Read Redis/Aurora connection parameters and secrets, read artifacts, write application logs."
  policy      = data.aws_iam_policy_document.app_access.json
}
