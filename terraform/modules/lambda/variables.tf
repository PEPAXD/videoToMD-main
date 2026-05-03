# ============================================================================
# Variables - Lambda Module
# ============================================================================

variable "project_name" {
  description = "Nombre del proyecto usado como prefijo en funciones Lambda"
  type        = string
}

variable "lambda_role_arn" {
  description = "ARN del rol IAM para ejecución de Lambda"
  type        = string
}

variable "bucket_name" {
  description = "Nombre del bucket S3 principal"
  type        = string
}

variable "bedrock_model_id" {
  description = "ID del modelo de Bedrock a utilizar"
  type        = string
}

variable "timeout_prepare" {
  description = "Timeout en segundos para prepare-prompt Lambda"
  type        = number
  default     = 30
}

variable "timeout_generate" {
  description = "Timeout en segundos para generate-markdown Lambda"
  type        = number
  default     = 60
}

variable "memory_size" {
  description = "Memoria en MB para las funciones Lambda"
  type        = number
  default     = 256
}
