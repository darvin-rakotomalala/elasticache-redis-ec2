#######################################################
# EC2 ROLE
#######################################################

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "app" {
  name               = "${var.naming_prefix}-app-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

# SSM Agent management (Session Manager, Run Command, State Manager) — this
# is what makes SSM-only access possible: no bastion, no SSH inbound, no
# public IP on the app tier.
resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.app.name
  policy_arn = "arn:${var.current_partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# CloudWatch Agent: publish custom metrics (CPU, memory, disk) and logs
resource "aws_iam_role_policy_attachment" "ec2_cloudwatch_agent" {
  role       = aws_iam_role.app.name
  policy_arn = "arn:${var.current_partition}:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_role_policy_attachment" "app_access" {
  role       = aws_iam_role.app.name
  policy_arn = aws_iam_policy.app_access.arn
}

resource "aws_iam_instance_profile" "app" {
  name = "${var.naming_prefix}-app-profile"
  role = aws_iam_role.app.name
}
