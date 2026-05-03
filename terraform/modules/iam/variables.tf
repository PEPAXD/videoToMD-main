# ============================================================================
# Variables - IAM Module
# ============================================================================

variable "project_name" {
  description = "Nombre del proyecto usado como prefijo en roles IAM"
  type        = string
}

variable "aws_account_id" {
  description = "ID de la cuenta AWS"
  type        = string
}

variable "aws_region" {
  description = "Región de AWS"
  type        = string
}

variable "bucket_name" {
  description = "Nombre del bucket S3 principal"
  type        = string
}

variable "lambda_function_arns" {
  description = "Lista de ARNs de funciones Lambda a las que Step Functions puede invocar"
  type        = list(string)
}

variable "state_machine_arn" {
  description = "ARN de la Step Function que EventBridge invocará"
  type        = string
}
