###########################################
## KMS
###########################################

# One customer-managed key for: Redis at rest, Aurora storage + Performance Insights, CloudWatch log groups,
# Secrets Manager secrets and the alarm SNS topic.
# Hardening option: split into one key per data domain if different teams own cache and logs.
locals {
  log_group_arn_patterns = [
    "arn:aws:logs:${var.primary_region}:${var.current_account_id}:log-group:/elasticache/${var.naming_prefix}/*",
    "arn:aws:logs:${var.primary_region}:${var.current_account_id}:log-group:/aws/ec2/${var.naming_prefix}/*",
    "arn:aws:logs:${var.primary_region}:${var.current_account_id}:log-group:/aws/rds/cluster/${var.naming_prefix}-aurora/*",
    "arn:aws:logs:${var.primary_region}:${var.current_account_id}:log-group:/aws/vpc/${var.naming_prefix}/*",
  ]
}

data "aws_iam_policy_document" "kms" {
  statement {
    sid       = "EnableIAMPolicies"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.current_account_id}:root"]
    }
  }

  # Merged from aws_kms_key_policy.encryption_secret_policy
  statement {
    sid = "AllowAccessThroughSecretsManager"
    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncrypt*",
      "kms:CreateGrant",
      "kms:DescribeKey",
      "kms:GenerateDataKey*",
    ]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [var.current_account_id]
    }

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.primary_region}.amazonaws.com"]
    }
  }

  # Merged from aws_kms_key_policy.encryption_rest_policy
  statement {
    sid = "AllowElastiCacheToUseTheKey"
    actions = [
      "kms:Decrypt",
      "kms:Encrypt",
      "kms:GenerateDataKey",
      "kms:ReEncrypt*",
      "kms:CreateGrant",
      "kms:DescribeKey",
    ]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["elasticache.amazonaws.com"]
    }
  }

  # The Redis slow/engine log statement from encryption_rest_policy is folded in here:
  # same principal and actions, so its two log ARNs are added to the existing condition values.
  statement {
    sid = "AllowCloudWatchLogs"
    actions = [
      "kms:Encrypt*",
      "kms:Decrypt*",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:Describe*",
    ]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["logs.${var.primary_region}.amazonaws.com"]
    }

    condition {
      test     = "ArnLike"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values = concat(
        local.log_group_arn_patterns,
        [var.log_group_slow_arn, var.log_group_engine_arn],
      )
    }
  }

  # Without this, alarm notifications to the encrypted SNS topic fail silently (spec 10.2).
  statement {
    sid       = "AllowCloudWatchAlarmsToPublishToEncryptedTopic"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey*"]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.current_account_id]
    }
  }
}

resource "aws_kms_key" "main" {
  description             = "Encryption key for ${var.naming_prefix} Redis, Aurora, S3, logs and secrets"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy                  = data.aws_iam_policy_document.kms.json
}

resource "aws_kms_alias" "main" {
  name          = "alias/${var.naming_prefix}-redis"
  target_key_id = aws_kms_key.main.key_id
}
