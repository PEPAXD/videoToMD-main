# ============================================================================
# Variables - EventBridge Module
# ============================================================================

variable "project_name" {
  description = "Nombre del proyecto usado como prefijo"
  type        = string
}

variable "bucket_name" {
  description = "Nombre del bucket S3 a monitorear"
  type        = string
}

variable "state_machine_arn" {
  description = "ARN de la Step Function a invocar"
  type        = string
}

variable "eventbridge_role_arn" {
  description = "ARN del rol IAM para EventBridge"
  type        = string
}

variable "trigger_prefix" {
  description = "Prefijo en S3 que activa el pipeline"
  type        = string
  default     = "videos/"
}
