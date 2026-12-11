# CloudWatch (CPU noeuds > 75 %) -> SNS -> Lambda (LabRole) -> DynamoDB + S3.

resource "aws_s3_bucket" "reports" {
  bucket        = var.reports_bucket_name
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "reports" {
  bucket                  = aws_s3_bucket.reports.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_sns_topic" "alerts" {
  name = "shopops-alerts"
}

data "archive_file" "lambda" {
  type        = "zip"
  source_file = "${path.module}/../lambda/incident_handler.py"
  output_path = "${path.module}/incident_handler.zip"
}

resource "aws_lambda_function" "incident_handler" {
  function_name    = "shopops-incident-handler"
  role             = data.aws_iam_role.lab_role.arn
  runtime          = "python3.12"
  handler          = "incident_handler.lambda_handler"
  timeout          = 30
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256

  environment {
    variables = {
      INCIDENTS_TABLE = aws_dynamodb_table.incidents.name
      REPORTS_BUCKET  = aws_s3_bucket.reports.bucket
    }
  }
}

resource "aws_lambda_permission" "sns_invoke" {
  statement_id  = "sns-invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.incident_handler.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.alerts.arn
}

resource "aws_sns_topic_subscription" "lambda" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.incident_handler.arn
}

resource "aws_cloudwatch_metric_alarm" "node_cpu_high" {
  alarm_name          = "shopops-eks-node-cpu-high"
  alarm_description   = "EKS node CPU > 75%"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 1
  threshold           = 75
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    AutoScalingGroupName = aws_eks_node_group.workers.resources[0].autoscaling_groups[0].name
  }
}
