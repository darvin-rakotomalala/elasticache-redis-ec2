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
# IAM POLICY - HUMAN ACCESS (SSM PORT FORWARDING)
#######################################################

# For people, NOT the instance role. Attach to an IAM user/group or SSO permission set so they can
# tunnel to Aurora through the instances from their workstation. Deliberately not attached to
# aws_iam_role.app: instances should not be able to start sessions on other instances.

data "aws_iam_policy_document" "ssm_port_forward" {
  statement {
    sid     = "StartSessionOnBastions"
    effect  = "Allow"
    actions = ["ssm:StartSession"]
    resources = [
      "arn:aws:ec2:us-east-1:583524027596:instance/i-063d7a1908fa95d36",
      "arn:aws:ec2:us-east-1:583524027596:instance/i-0ad10d7dd2a4f575b",
      "arn:aws:ssm:us-east-1::document/AWS-StartPortForwardingSessionToRemoteHost",
    ]
  }

  statement {
    sid       = "ManageOwnSessions"
    effect    = "Allow"
    actions   = ["ssm:TerminateSession", "ssm:ResumeSession"]
    resources = ["arn:aws:ssm:*:*:session/$${aws:userid}-*"]
  }
}

resource "aws_iam_policy" "ssm_port_forward" {
  name        = "${var.naming_prefix}-ssm-port-forward"
  path        = "/"
  description = "Allow SSM port forwarding sessions to the app instances (for human users, not the instance role)."
  policy      = data.aws_iam_policy_document.ssm_port_forward.json
}
