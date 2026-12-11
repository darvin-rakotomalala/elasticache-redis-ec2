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

#######################################################
# IAM ROLE POLICY - SSM SEND COMMAND (EC2 APP ROLE)
#######################################################

# Inline policy attached to the EC2 app role (aws_iam_role.ec2_app, which uses
# data.aws_iam_policy_document.ec2_assume_role as its trust policy).

resource "aws_iam_role_policy" "ec2_app_ssm_send_command" {
  name = "${var.naming_prefix}-ssm-send-command-policy"
  role = aws_iam_role.app.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowSSMSendCommandToTaggedInstances"
        Effect = "Allow"
        Action = [
          "ssm:SendCommand"
        ]
        Resource = [
          "arn:${var.current_partition}:ec2:${var.primary_region}:${var.current_account_id}:instance/*",
          "arn:${var.current_partition}:ssm:${var.primary_region}::document/AWS-RunShellScript",
          "arn:${var.current_partition}:ssm:${var.primary_region}::document/AWS-RunPowerShellScript"
        ]
      },
      {
        Sid    = "AllowSSMReadCommandResults"
        Effect = "Allow"
        Action = [
          "ssm:GetCommandInvocation",
          "ssm:ListCommandInvocations",
          "ssm:ListCommands"
        ]
        # GetCommandInvocation & ListCommands do not support resource-level permissions
        Resource = "*"
      }
    ]
  })
}
