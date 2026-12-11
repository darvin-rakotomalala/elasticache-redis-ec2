###########################################
## SNS VARIABLES
###########################################

variable "naming_prefix" {
  description = "Naming prefix"
  type        = string
}

variable "common_tags" {}

variable "alarm_email_addresses" {
  description = "E-mail addresses subscribed to the new SNS topic (ignored when alarm_sns_topic_arn is set). Each address must confirm the subscription."
  type        = list(string)
}

variable "kms_key_arn" {
  description = "ARN of the customer-managed KMS key. Use this for kms_key_id / kms_key_arn arguments on dependent resources."
  type        = string
}

variable "current_account_id" {
  description = "Current account ID"
  type        = string
}
