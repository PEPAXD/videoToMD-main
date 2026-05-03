#!/bin/bash
# ============================================================================
# Script de Deployment para br-videoToMD Infrastructure
# ============================================================================
# Automatiza el proceso de despliegue de Terraform
# Uso: ./deploy.sh [plan|apply|destroy]
# ============================================================================

set -e  # Exit on error

# Colores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Funciones de utilidad
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Verificar que estamos en el directorio correcto
if [ ! -f "main.tf" ]; then
    log_error "main.tf no encontrado. Ejecuta este script desde el directorio terraform/"
    exit 1
fi

# Verificar que AWS CLI está configurado
if ! command -v aws &> /dev/null; then
    log_error "AWS CLI no está instalado"
    exit 1
fi

# Verificar credenciales AWS
log_info "Verificando credenciales AWS..."
if ! aws sts get-caller-identity &> /dev/null; then
    log_error "Credenciales AWS no válidas. Configura AWS CLI primero."
    exit 1
fi

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region || echo "us-east-1")

log_info "Cuenta AWS: $ACCOUNT_ID"
log_info "Región: $REGION"

# Verificar código Lambda
log_info "Verificando código Lambda..."
if [ ! -f "../lambda/prepare_prompt.zip" ]; then
    log_warn "prepare_prompt.zip no encontrado"
    log_info "Empaquetando prepare_prompt..."
    if [ -d "../lambda/prepare_prompt" ]; then
        cd ../lambda/prepare_prompt
        zip -r ../prepare_prompt.zip . > /dev/null
        cd ../../terraform
        log_info "prepare_prompt.zip creado"
    else
        log_error "Directorio ../lambda/prepare_prompt no existe"
        exit 1
    fi
fi

if [ ! -f "../lambda/generate_markdown.zip" ]; then
    log_warn "generate_markdown.zip no encontrado"
    log_info "Empaquetando generate_markdown..."
    if [ -d "../lambda/generate_markdown" ]; then
        cd ../lambda/generate_markdown
        zip -r ../generate_markdown.zip . > /dev/null
        cd ../../terraform
        log_info "generate_markdown.zip creado"
    else
        log_error "Directorio ../lambda/generate_markdown no existe"
        exit 1
    fi
fi

# Verificar archivo de variables
if [ ! -f "terraform.tfvars" ]; then
    log_warn "terraform.tfvars no encontrado"
    if [ -f "terraform.tfvars.example" ]; then
        log_info "Copiando terraform.tfvars.example -> terraform.tfvars"
        cp terraform.tfvars.example terraform.tfvars
        log_warn "IMPORTANTE: Revisa y ajusta terraform.tfvars antes de continuar"
        read -p "Presiona Enter para continuar o Ctrl+C para cancelar..."
    else
        log_error "terraform.tfvars.example no encontrado"
        exit 1
    fi
fi

# Determinar acción
ACTION=${1:-"plan"}

case $ACTION in
    init)
        log_info "Inicializando Terraform..."
        terraform init
        ;;

    plan)
        log_info "Generando plan de ejecución..."
        terraform init -upgrade
        terraform plan -out=tfplan
        log_info "Plan guardado en tfplan"
        log_info "Para aplicar, ejecuta: ./deploy.sh apply"
        ;;

    apply)
        log_info "Aplicando infraestructura..."

        if [ ! -f "tfplan" ]; then
            log_warn "No se encontró tfplan. Generando plan primero..."
            terraform plan -out=tfplan
        fi

        log_warn "Esto creará recursos en AWS que pueden incurrir en costos"
        read -p "¿Continuar? (yes/no): " CONFIRM

        if [ "$CONFIRM" != "yes" ]; then
            log_info "Deployment cancelado"
            exit 0
        fi

        terraform apply tfplan
        rm -f tfplan

        log_info "Deployment completado exitosamente"
        log_info "Ejecutando terraform output para ver información..."
        terraform output
        ;;

    destroy)
        log_error "CUIDADO: Esto eliminará TODA la infraestructura"
        log_warn "Bucket S3: Se debe vaciar manualmente antes de destruir"

        read -p "¿Estás seguro? (yes/no): " CONFIRM

        if [ "$CONFIRM" != "yes" ]; then
            log_info "Destrucción cancelada"
            exit 0
        fi

        # Intentar vaciar bucket
        BUCKET_NAME=$(terraform output -raw bucket_name 2>/dev/null || echo "br-videotomd")

        log_info "Intentando vaciar bucket S3: $BUCKET_NAME"
        if aws s3 ls "s3://$BUCKET_NAME" &> /dev/null; then
            log_warn "Vaciando bucket..."
            aws s3 rm "s3://$BUCKET_NAME" --recursive
        fi

        terraform destroy

        log_info "Infraestructura destruida"
        ;;

    validate)
        log_info "Validando configuración de Terraform..."
        terraform init -backend=false
        terraform validate
        log_info "Configuración válida"
        ;;

    fmt)
        log_info "Formateando archivos Terraform..."
        terraform fmt -recursive
        log_info "Formateo completado"
        ;;

    output)
        log_info "Mostrando outputs de Terraform..."
        terraform output
        ;;

    *)
        log_error "Acción no reconocida: $ACTION"
        echo ""
        echo "Uso: ./deploy.sh [ACCIÓN]"
        echo ""
        echo "Acciones disponibles:"
        echo "  init      - Inicializar Terraform"
        echo "  plan      - Generar plan de ejecución"
        echo "  apply     - Aplicar infraestructura (crear recursos)"
        echo "  destroy   - Destruir toda la infraestructura"
        echo "  validate  - Validar sintaxis de Terraform"
        echo "  fmt       - Formatear archivos .tf"
        echo "  output    - Mostrar outputs"
        echo ""
        exit 1
        ;;
esac

log_info "Operación completada"
