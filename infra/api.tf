# Visitor counter: CloudFront /api/* -> API Gateway (HTTP API) -> Lambda -> DynamoDB

resource "aws_dynamodb_table" "visits" {
  name         = "${var.project_name}-visits"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "id"

  attribute {
    name = "id"
    type = "S"
  }

  server_side_encryption {
    enabled = true
  }

  point_in_time_recovery {
    enabled = false # a visit counter is not worth the extra cost
  }
}

data "archive_file" "visits" {
  type        = "zip"
  source_file = "${path.module}/lambda/visits.py"
  output_path = "${path.module}/build/visits.zip"
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "visits" {
  name                 = "${var.project_name}-visits-lambda"
  assume_role_policy   = data.aws_iam_policy_document.lambda_assume.json
  permissions_boundary = local.permissions_boundary_arn
}

# Least privilege: only the two DynamoDB actions the function uses, on this one table.
data "aws_iam_policy_document" "visits" {
  statement {
    actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
    resources = [aws_dynamodb_table.visits.arn]
  }
  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.visits.arn}:*"]
  }
  statement {
    actions   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "visits" {
  name   = "visits"
  role   = aws_iam_role.visits.id
  policy = data.aws_iam_policy_document.visits.json
}

resource "aws_cloudwatch_log_group" "visits" {
  name              = "/aws/lambda/${var.project_name}-visits"
  retention_in_days = 14
}

resource "aws_lambda_function" "visits" {
  function_name    = "${var.project_name}-visits"
  role             = aws_iam_role.visits.arn
  runtime          = "python3.12"
  handler          = "visits.handler"
  filename         = data.archive_file.visits.output_path
  source_code_hash = data.archive_file.visits.output_base64sha256
  timeout          = 15
  memory_size      = 128
  architectures    = ["arm64"]

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.visits.name
    }
  }

  tracing_config {
    mode = "Active"
  }

  depends_on = [aws_cloudwatch_log_group.visits, aws_iam_role_policy.visits]
}

resource "aws_apigatewayv2_api" "visits" {
  name          = "${var.project_name}-api"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "visits" {
  api_id                 = aws_apigatewayv2_api.visits.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.visits.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "visits" {
  for_each  = toset(["GET /api/visits", "POST /api/visits"])
  api_id    = aws_apigatewayv2_api.visits.id
  route_key = each.key
  target    = "integrations/${aws_apigatewayv2_integration.visits.id}"
}

# Throttling caps the worst-case bill if someone hammers the endpoint.
resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.visits.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_burst_limit = 20
    throttling_rate_limit  = 10
  }
}

resource "aws_lambda_permission" "apigw" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.visits.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.visits.execution_arn}/*/*"
}
