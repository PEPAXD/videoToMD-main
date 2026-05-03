#!/bin/bash
# ============================================================================
# Script de Testing para br-videoToMD Pipeline
# ============================================================================
# Prueba el pipeline completo subiendo un video de test
# Uso: ./test-pipeline.sh <video-file>
# ============================================================================

set -e

# Colores
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Verificar argumentos
if [ $# -lt 1 ]; then
    log_error "Debes proporcionar un archivo de video"
    echo "Uso: ./test-pipeline.sh <video-file>"
    exit 1
fi

VIDEO_FILE=$1

if [ ! -f "$VIDEO_FILE" ]; then
    log_error "Archivo no encontrado: $VIDEO_FILE"
    exit 1
fi

# Obtener bucket name de Terraform output
log_info "Obteniendo información del bucket..."
BUCKET_NAME=$(terraform output -raw bucket_name 2>/dev/null)

if [ -z "$BUCKET_NAME" ]; then
    log_error "No se pudo obtener bucket_name. ¿Está desplegada la infraestructura?"
    log_info "Ejecuta: terraform output bucket_name"
    exit 1
fi

log_info "Bucket: $BUCKET_NAME"

# Obtener ARN de la state machine
STATE_MACHINE_ARN=$(terraform output -raw state_machine_arn 2>/dev/null)

if [ -z "$STATE_MACHINE_ARN" ]; then
    log_error "No se pudo obtener state_machine_arn"
    exit 1
fi

log_info "State Machine: $STATE_MACHINE_ARN"

# Subir video a S3
VIDEO_NAME=$(basename "$VIDEO_FILE")
S3_PATH="s3://$BUCKET_NAME/videos/$VIDEO_NAME"

log_info "Subiendo video a S3..."
aws s3 cp "$VIDEO_FILE" "$S3_PATH"

log_info "Video subido: $S3_PATH"
log_warn "El pipeline debería iniciarse automáticamente en unos segundos"

# Esperar un momento
sleep 5

# Listar ejecuciones recientes
log_info "Buscando ejecuciones del pipeline..."
EXECUTIONS=$(aws stepfunctions list-executions \
    --state-machine-arn "$STATE_MACHINE_ARN" \
    --max-results 5 \
    --query 'executions[?status==`RUNNING`]' \
    --output json)

NUM_RUNNING=$(echo "$EXECUTIONS" | jq '. | length')

if [ "$NUM_RUNNING" -gt 0 ]; then
    log_info "Encontradas $NUM_RUNNING ejecuciones en curso"

    EXECUTION_ARN=$(echo "$EXECUTIONS" | jq -r '.[0].executionArn')
    EXECUTION_NAME=$(echo "$EXECUTIONS" | jq -r '.[0].name')

    log_info "Ejecución: $EXECUTION_NAME"
    log_info "ARN: $EXECUTION_ARN"

    # URL de la consola
    REGION=$(aws configure get region || echo "us-east-1")
    CONSOLE_URL="https://console.aws.amazon.com/states/home?region=$REGION#/executions/details/$EXECUTION_ARN"

    echo ""
    log_info "Monitorea la ejecución en:"
    echo "$CONSOLE_URL"
    echo ""

    # Ofrecer seguimiento en tiempo real
    read -p "¿Monitorear el estado en tiempo real? (y/n): " MONITOR

    if [ "$MONITOR" == "y" ]; then
        log_info "Monitoreando ejecución (Ctrl+C para salir)..."

        while true; do
            STATUS=$(aws stepfunctions describe-execution \
                --execution-arn "$EXECUTION_ARN" \
                --query 'status' \
                --output text)

            TIMESTAMP=$(date '+%H:%M:%S')
            echo -ne "\r[$TIMESTAMP] Estado: $STATUS    "

            if [ "$STATUS" == "SUCCEEDED" ]; then
                echo ""
                log_info "Pipeline completado exitosamente"

                # Buscar archivo de salida
                OUTPUT_FILE="output/${VIDEO_NAME%.*}.md"
                log_info "Buscando archivo de salida: $OUTPUT_FILE"

                if aws s3 ls "s3://$BUCKET_NAME/$OUTPUT_FILE" &>/dev/null; then
                    log_info "Archivo encontrado: s3://$BUCKET_NAME/$OUTPUT_FILE"

                    read -p "¿Descargar resultado? (y/n): " DOWNLOAD
                    if [ "$DOWNLOAD" == "y" ]; then
                        OUTPUT_LOCAL="./resultado-${VIDEO_NAME%.*}.md"
                        aws s3 cp "s3://$BUCKET_NAME/$OUTPUT_FILE" "$OUTPUT_LOCAL"
                        log_info "Resultado descargado: $OUTPUT_LOCAL"
                        log_info "Mostrando primeras líneas:"
                        echo ""
                        head -20 "$OUTPUT_LOCAL"
                    fi
                else
                    log_warn "Archivo de salida no encontrado aún"
                fi

                break
            elif [ "$STATUS" == "FAILED" ] || [ "$STATUS" == "TIMED_OUT" ] || [ "$STATUS" == "ABORTED" ]; then
                echo ""
                log_error "Pipeline falló con estado: $STATUS"

                # Obtener detalles del error
                ERROR=$(aws stepfunctions describe-execution \
                    --execution-arn "$EXECUTION_ARN" \
                    --query 'cause' \
                    --output text 2>/dev/null || echo "No disponible")

                if [ "$ERROR" != "None" ] && [ "$ERROR" != "No disponible" ]; then
                    log_error "Causa: $ERROR"
                fi

                log_info "Revisa los logs en CloudWatch o la consola de Step Functions"
                break
            fi

            sleep 10
        done
    fi
else
    log_warn "No se encontraron ejecuciones en curso"
    log_info "El pipeline puede tardar unos segundos en iniciar"
    log_info "Verifica manualmente en la consola de Step Functions"
fi

echo ""
log_info "Para ver todas las ejecuciones:"
echo "  aws stepfunctions list-executions --state-machine-arn $STATE_MACHINE_ARN"
echo ""
log_info "Para listar archivos de salida:"
echo "  aws s3 ls s3://$BUCKET_NAME/output/"
