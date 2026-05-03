# ============================================================================
# Lambda Module - Funciones de procesamiento
# ============================================================================
# Este módulo crea las funciones Lambda del pipeline:
# 1. prepare-prompt: Lee transcripción de S3 y prepara prompt para Bedrock
# 2. generate-markdown: Escribe el markdown final en S3
# ============================================================================

# ----------------------------------------------------------------------------
# Lambda Function: prepare-prompt
# ----------------------------------------------------------------------------
# Lee el archivo de transcripción desde S3 y construye el prompt para Bedrock

resource "aws_lambda_function" "prepare_prompt" {
  function_name = "${var.project_name}-prepare-prompt"
  role          = var.lambda_role_arn
  handler       = "handler.lambda_handler"
  runtime       = "python3.12"
  timeout       = var.timeout_prepare
  memory_size   = var.memory_size

  # Código descargado desde AWS Lambda existente
  filename         = "${path.root}/../lambda/prepare_prompt.zip"
  source_code_hash = filebase64sha256("${path.root}/../lambda/prepare_prompt.zip")

  environment {
    variables = {
      BUCKET_NAME = var.bucket_name
    }
  }

  description = "Lee transcripción de Transcribe y prepara prompt para Bedrock"

  tags = {
    Name      = "${var.project_name}-prepare-prompt"
    Component = "Lambda"
    Purpose   = "PreparePrompt"
  }

  lifecycle {
    # Ignorar cambios en código - se gestiona externamente
    ignore_changes = [
      filename,
      source_code_hash
    ]
  }
}

# CloudWatch Log Group para prepare-prompt
resource "aws_cloudwatch_log_group" "prepare_prompt" {
  name              = "/aws/lambda/${aws_lambda_function.prepare_prompt.function_name}"
  retention_in_days = 7

  tags = {
    Name = "${var.project_name}-prepare-prompt-logs"
  }
}

# ----------------------------------------------------------------------------
# Lambda Function: generate-markdown
# ----------------------------------------------------------------------------
# Recibe el markdown de Bedrock y lo escribe en S3

resource "aws_lambda_function" "generate_markdown" {
  function_name = "${var.project_name}-generate-markdown"
  role          = var.lambda_role_arn
  handler       = "handler.lambda_handler"
  runtime       = "python3.12"
  timeout       = var.timeout_generate
  memory_size   = var.memory_size

  # Código descargado desde AWS Lambda existente
  filename         = "${path.root}/../lambda/generate_markdown.zip"
  source_code_hash = filebase64sha256("${path.root}/../lambda/generate_markdown.zip")

  environment {
    variables = {
      BUCKET_NAME = var.bucket_name
      OUTPUT_PATH = "output/"
    }
  }

  description = "Escribe el markdown generado por Bedrock en S3"

  tags = {
    Name      = "${var.project_name}-generate-markdown"
    Component = "Lambda"
    Purpose   = "GenerateMarkdown"
  }

  lifecycle {
    # Ignorar cambios en código - se gestiona externamente
    ignore_changes = [
      filename,
      source_code_hash
    ]
  }
}

# CloudWatch Log Group para generate-markdown
resource "aws_cloudwatch_log_group" "generate_markdown" {
  name              = "/aws/lambda/${aws_lambda_function.generate_markdown.function_name}"
  retention_in_days = 7

  tags = {
    Name = "${var.project_name}-generate-markdown-logs"
  }
}
