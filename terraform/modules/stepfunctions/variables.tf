# ============================================================================
# Variables - Step Functions Module
# ============================================================================

variable "project_name" {
  description = "Nombre del proyecto usado como prefijo"
  type        = string
}

variable "sfn_role_arn" {
  description = "ARN del rol IAM para Step Functions"
  type        = string
}

variable "mediaconvert_role_arn" {
  description = "ARN del rol IAM para MediaConvert"
  type        = string
}

variable "bucket_name" {
  description = "Nombre del bucket S3 principal"
  type        = string
}

variable "lambda_prepare_arn" {
  description = "ARN de la función Lambda prepare-prompt"
  type        = string
}

variable "lambda_generate_arn" {
  description = "ARN de la función Lambda generate-markdown"
  type        = string
}

variable "bedrock_model_id" {
  description = "ID del modelo de Bedrock a utilizar"
  type        = string
}

variable "transcribe_language" {
  description = "Código de idioma para Amazon Transcribe"
  type        = string
  default     = "es-US"
}

variable "max_speakers" {
  description = "Número máximo de speakers para diarización"
  type        = number
  default     = 5
}
