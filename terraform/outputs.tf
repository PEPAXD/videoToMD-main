# ============================================================================
# Outputs - Información de recursos creados
# ============================================================================

# ----------------------------------------------------------------------------
# S3 Bucket
# ----------------------------------------------------------------------------

output "bucket_name" {
  description = "Nombre del bucket S3 principal"
  value       = module.storage.bucket_name
}

output "bucket_arn" {
  description = "ARN del bucket S3 principal"
  value       = module.storage.bucket_arn
}

output "video_upload_path" {
  description = "Path en S3 donde subir videos para procesamiento"
  value       = "s3://${module.storage.bucket_name}/${var.s3_trigger_prefix}"
}

# ----------------------------------------------------------------------------
# Step Functions
# ----------------------------------------------------------------------------

output "state_machine_arn" {
  description = "ARN de la Step Function principal"
  value       = module.stepfunctions.state_machine_arn
}

output "state_machine_name" {
  description = "Nombre de la Step Function"
  value       = module.stepfunctions.state_machine_name
}

output "state_machine_console_url" {
  description = "URL de la consola de AWS para la Step Function"
  value       = "https://console.aws.amazon.com/states/home?region=${var.aws_region}#/statemachines/view/${module.stepfunctions.state_machine_arn}"
}

# ----------------------------------------------------------------------------
# Lambda Functions
# ----------------------------------------------------------------------------

output "lambda_prepare_prompt_arn" {
  description = "ARN de la función Lambda prepare-prompt"
  value       = module.lambda.prepare_prompt_arn
}

output "lambda_generate_markdown_arn" {
  description = "ARN de la función Lambda generate-markdown"
  value       = module.lambda.generate_markdown_arn
}

output "lambda_function_names" {
  description = "Nombres de todas las funciones Lambda creadas"
  value       = module.lambda.function_names
}

# ----------------------------------------------------------------------------
# IAM Roles
# ----------------------------------------------------------------------------

output "iam_role_arns" {
  description = "ARNs de todos los roles IAM creados"
  value = {
    lambda        = module.iam.lambda_role_arn
    stepfunctions = module.iam.sfn_role_arn
    mediaconvert  = module.iam.mediaconvert_role_arn
    eventbridge   = module.iam.eventbridge_role_arn
  }
}

# ----------------------------------------------------------------------------
# EventBridge
# ----------------------------------------------------------------------------

output "eventbridge_rule_name" {
  description = "Nombre de la regla EventBridge"
  value       = module.eventbridge.rule_name
}

output "eventbridge_rule_arn" {
  description = "ARN de la regla EventBridge"
  value       = module.eventbridge.rule_arn
}

# ----------------------------------------------------------------------------
# Instrucciones de uso
# ----------------------------------------------------------------------------

output "usage_instructions" {
  description = "Instrucciones para usar el pipeline"
  value       = <<-EOT

  ================================
  br-videoToMD Pipeline Desplegado
  ================================

  1. Sube un video a: ${module.storage.bucket_name}/${var.s3_trigger_prefix}

     aws s3 cp video.mp4 s3://${module.storage.bucket_name}/${var.s3_trigger_prefix}

  2. El pipeline se ejecutará automáticamente

  3. Monitorea la ejecución en:
     https://console.aws.amazon.com/states/home?region=${var.aws_region}#/statemachines/view/${module.stepfunctions.state_machine_arn}

  4. El resultado estará en: s3://${module.storage.bucket_name}/output/

  EOT
}
