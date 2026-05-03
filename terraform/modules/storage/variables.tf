# ============================================================================
# Variables - Storage Module
# ============================================================================

variable "project_name" {
  description = "Nombre del proyecto usado como nombre del bucket"
  type        = string
}

variable "environment" {
  description = "Entorno de despliegue"
  type        = string
}
