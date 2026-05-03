# ============================================================================
# br-videoToMD Infrastructure - Main Configuration
# ============================================================================
# Pipeline de conversión de video a Markdown usando:
# - AWS MediaConvert (extracción de audio)
# - Amazon Transcribe (transcripción con speaker diarization)
# - Amazon Bedrock (Claude para estructurar contenido)
# - AWS Step Functions (orquestación)
# ============================================================================

terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
      Repository  = "br-videoToMD"
    }
  }
}

# ============================================================================
# Data Sources
# ============================================================================

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ============================================================================
# IAM Module - Roles y políticas para todos los servicios
# ============================================================================

module "iam" {
  source = "./modules/iam"

  project_name         = var.project_name
  aws_account_id       = data.aws_caller_identity.current.account_id
  aws_region           = data.aws_region.current.name
  bucket_name          = module.storage.bucket_name
  lambda_function_arns = module.lambda.function_arns
  state_machine_arn    = module.stepfunctions.state_machine_arn
}

# ============================================================================
# Storage Module - S3 bucket unificado
# ============================================================================

module "storage" {
  source = "./modules/storage"

  project_name = var.project_name
  environment  = var.environment
}

# ============================================================================
# Lambda Module - Funciones de procesamiento
# ============================================================================

module "lambda" {
  source = "./modules/lambda"

  project_name     = var.project_name
  lambda_role_arn  = module.iam.lambda_role_arn
  bucket_name      = module.storage.bucket_name
  bedrock_model_id = var.bedrock_model_id
  timeout_prepare  = var.lambda_timeout_prepare
  timeout_generate = var.lambda_timeout_generate
  memory_size      = var.lambda_memory_size
}

# ============================================================================
# Step Functions Module - State machine de orquestación
# ============================================================================

module "stepfunctions" {
  source = "./modules/stepfunctions"

  project_name          = var.project_name
  sfn_role_arn          = module.iam.sfn_role_arn
  mediaconvert_role_arn = module.iam.mediaconvert_role_arn
  bucket_name           = module.storage.bucket_name
  lambda_prepare_arn    = module.lambda.prepare_prompt_arn
  lambda_generate_arn   = module.lambda.generate_markdown_arn
  bedrock_model_id      = var.bedrock_model_id
  transcribe_language   = var.transcribe_language
  max_speakers          = var.transcribe_max_speakers
}

# ============================================================================
# EventBridge Module - Trigger automático desde S3
# ============================================================================

module "eventbridge" {
  source = "./modules/eventbridge"

  project_name         = var.project_name
  bucket_name          = module.storage.bucket_name
  state_machine_arn    = module.stepfunctions.state_machine_arn
  eventbridge_role_arn = module.iam.eventbridge_role_arn
  trigger_prefix       = var.s3_trigger_prefix
}
