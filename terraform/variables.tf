# ============================================================================
# Variables de configuración para br-videoToMD Infrastructure
# ============================================================================

# ----------------------------------------------------------------------------
# Configuración General
# ----------------------------------------------------------------------------

variable "project_name" {
  description = "Nombre del proyecto usado como prefijo en todos los recursos"
  type        = string
  default     = "br-videotomd"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name))
    error_message = "El nombre del proyecto solo puede contener letras minúsculas, números y guiones."
  }
}

variable "environment" {
  description = "Entorno de despliegue (dev, staging, prod)"
  type        = string
  default     = "prod"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "El ambiente debe ser dev, staging o prod."
  }
}

variable "aws_region" {
  description = "Región de AWS donde se desplegarán los recursos"
  type        = string
  default     = "us-east-1"
}

# ----------------------------------------------------------------------------
# Configuración de Lambda
# ----------------------------------------------------------------------------

variable "lambda_memory_size" {
  description = "Memoria asignada a las funciones Lambda (MB)"
  type        = number
  default     = 256

  validation {
    condition     = var.lambda_memory_size >= 128 && var.lambda_memory_size <= 10240
    error_message = "La memoria Lambda debe estar entre 128 MB y 10240 MB."
  }
}

variable "lambda_timeout_prepare" {
  description = "Timeout para Lambda prepare-prompt (segundos)"
  type        = number
  default     = 30
}

variable "lambda_timeout_generate" {
  description = "Timeout para Lambda generate-markdown (segundos)"
  type        = number
  default     = 60
}

# ----------------------------------------------------------------------------
# Configuración de Bedrock
# ----------------------------------------------------------------------------

variable "bedrock_model_id" {
  description = "ID del modelo de Bedrock (Claude) a utilizar"
  type        = string
  default     = "us.anthropic.claude-sonnet-4-5-20250929-v1:0"

  validation {
    condition     = can(regex("^(us\\.)?anthropic\\.claude-.*", var.bedrock_model_id))
    error_message = "Debe ser un modelo válido de Anthropic Claude en Bedrock."
  }
}

# ----------------------------------------------------------------------------
# Configuración de Amazon Transcribe
# ----------------------------------------------------------------------------

variable "transcribe_language" {
  description = "Código de idioma para Amazon Transcribe"
  type        = string
  default     = "es-US"

  validation {
    condition     = contains(["es-US", "es-ES", "en-US", "pt-BR"], var.transcribe_language)
    error_message = "El idioma debe ser es-US, es-ES, en-US o pt-BR."
  }
}

variable "transcribe_max_speakers" {
  description = "Número máximo de speakers para diarización"
  type        = number
  default     = 5

  validation {
    condition     = var.transcribe_max_speakers >= 2 && var.transcribe_max_speakers <= 10
    error_message = "El número de speakers debe estar entre 2 y 10."
  }
}

# ----------------------------------------------------------------------------
# Configuración de EventBridge / S3
# ----------------------------------------------------------------------------

variable "s3_trigger_prefix" {
  description = "Prefijo en S3 que activa el pipeline (ej: videos/)"
  type        = string
  default     = "videos/"

  validation {
    condition     = can(regex("^[a-zA-Z0-9/_-]+/$", var.s3_trigger_prefix))
    error_message = "El prefijo debe terminar con / y contener solo caracteres alfanuméricos, guiones, guiones bajos y barras."
  }
}

# ----------------------------------------------------------------------------
# Tags adicionales (opcional)
# ----------------------------------------------------------------------------

variable "additional_tags" {
  description = "Tags adicionales para aplicar a todos los recursos"
  type        = map(string)
  default     = {}
}
