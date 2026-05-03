# Quick Start - br-videoToMD Terraform

Guía rápida para desplegar la infraestructura en 5 minutos.

## Requisitos Previos

- AWS CLI configurado con credenciales válidas
- Terraform >= 1.0 instalado
- Acceso a Amazon Bedrock habilitado (Claude models)
- Permisos IAM para crear recursos

## Verificación Rápida

```bash
# Verificar AWS
aws sts get-caller-identity

# Verificar Terraform
terraform version

# Verificar acceso a Bedrock (región us-east-1)
aws bedrock list-foundation-models --region us-east-1 | grep claude
```

## Despliegue en 5 Pasos

### 1. Preparar Código Lambda

```bash
cd ../lambda

# Crear directorios si no existen
mkdir -p prepare_prompt generate_markdown

# Crear archivos handler básicos (o usar código existente)
# prepare_prompt/handler.py
# generate_markdown/handler.py

# Empaquetar
cd prepare_prompt && zip -r ../prepare_prompt.zip . && cd ..
cd generate_markdown && zip -r ../generate_markdown.zip . && cd ..
cd ../terraform
```

### 2. Configurar Variables

```bash
cp terraform.tfvars.example terraform.tfvars

# Editar según tu entorno (opcional, defaults funcionan)
nano terraform.tfvars
```

### 3. Desplegar

```bash
./deploy.sh apply
```

O manualmente:

```bash
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

### 4. Probar

```bash
# Subir un video de test
aws s3 cp video-test.mp4 s3://br-videotomd/videos/

# Monitorear
./test-pipeline.sh video-test.mp4
```

### 5. Ver Resultado

```bash
# Listar outputs generados
aws s3 ls s3://br-videotomd/output/

# Descargar resultado
aws s3 cp s3://br-videotomd/output/video-test.md ./resultado.md
```

## Comandos Útiles

### Ver Outputs

```bash
terraform output
```

### Ver Ejecuciones del Pipeline

```bash
aws stepfunctions list-executions \
  --state-machine-arn $(terraform output -raw state_machine_arn) \
  --max-results 5
```

### Ver Logs

```bash
# Logs de Step Function
aws logs tail /aws/stepfunctions/br-videotomd-pipeline --follow

# Logs de Lambda prepare-prompt
aws logs tail /aws/lambda/br-videotomd-prepare-prompt --follow

# Logs de Lambda generate-markdown
aws logs tail /aws/lambda/br-videotomd-generate-markdown --follow
```

### Limpiar Bucket Temporal

```bash
# Los archivos en temp/ se eliminan automáticamente después de 7 días
# Para limpiar manualmente:
aws s3 rm s3://br-videotomd/temp/ --recursive
```

## Troubleshooting Rápido

### Error: "No such file: prepare_prompt.zip"

```bash
cd ../lambda
# Crear y empaquetar las funciones Lambda primero
```

### Error: Bedrock "AccessDeniedException"

1. Ve a AWS Console -> Amazon Bedrock -> Model access
2. Habilita Claude models
3. Espera 2-3 minutos
4. Reintenta

### Pipeline no inicia

```bash
# Verificar que EventBridge está configurado
aws events describe-rule --name br-videotomd-s3-trigger

# Verificar notificaciones de S3
aws s3api get-bucket-notification-configuration --bucket br-videotomd
```

### Pipeline falla en MediaConvert

```bash
# Verificar logs de Step Function
aws stepfunctions describe-execution \
  --execution-arn <ARN> \
  --query 'cause'
```

## Estructura de Archivos

```
terraform/
├── main.tf                    # Configuración principal
├── variables.tf               # Definición de variables
├── outputs.tf                 # Outputs del deployment
├── terraform.tfvars.example   # Ejemplo de configuración
│
├── modules/
│   ├── iam/                  # Roles y políticas IAM
│   ├── lambda/               # Funciones Lambda
│   ├── stepfunctions/        # State machine
│   ├── storage/              # S3 bucket
│   └── eventbridge/          # Trigger automático
│
├── deploy.sh                 # Script de deployment
├── test-pipeline.sh          # Script de testing
│
├── README.md                 # Documentación completa
├── ARCHITECTURE.md           # Arquitectura detallada
├── MIGRATION.md              # Guía de migración
└── QUICKSTART.md             # Esta guía
```

## Recursos Creados

| Recurso | Nombre | Costo Estimado |
|---------|--------|----------------|
| S3 Bucket | `br-videotomd` | $0.023/GB/mes |
| Lambda (2x) | `br-videotomd-*` | Free tier (< 1M requests) |
| Step Function | `br-videotomd-pipeline` | $0.025/1000 transiciones |
| IAM Roles (4x) | `br-videotomd-*-role` | Gratis |
| EventBridge Rule | `br-videotomd-s3-trigger` | Gratis (< 1M events) |
| CloudWatch Logs | `/aws/lambda/*`, `/aws/stepfunctions/*` | $0.50/GB |

**Costo por video procesado** (10 min): ~$0.50-1.00

Desglose:
- MediaConvert: $0.15
- Transcribe: $0.24
- Bedrock: $0.10-0.50
- Otros: $0.01

## Configuración de Producción

Para uso en producción, considera:

### 1. Backend Remoto para Terraform State

```hcl
# backend.tf
terraform {
  backend "s3" {
    bucket         = "tu-bucket-terraform-state"
    key            = "br-videotomd/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}
```

### 2. Alarmas CloudWatch

```bash
# Alarma de fallos del pipeline
aws cloudwatch put-metric-alarm \
  --alarm-name br-videotomd-pipeline-failures \
  --alarm-description "Alerta cuando pipeline falla" \
  --metric-name ExecutionsFailed \
  --namespace AWS/States \
  --statistic Sum \
  --period 300 \
  --threshold 1 \
  --comparison-operator GreaterThanThreshold \
  --dimensions Name=StateMachineArn,Value=$(terraform output -raw state_machine_arn)
```

### 3. Tags de Recursos

Edita `terraform.tfvars`:

```hcl
additional_tags = {
  Owner       = "Data Team"
  CostCenter  = "AI-ML"
  Environment = "Production"
  Compliance  = "GDPR"
}
```

### 4. Versionado de Lambda

```bash
# Publicar versión de Lambda
aws lambda publish-version --function-name br-videotomd-prepare-prompt

# Crear alias
aws lambda create-alias \
  --function-name br-videotomd-prepare-prompt \
  --name PROD \
  --function-version 1
```

## Comandos de Mantenimiento

### Actualizar Código Lambda

```bash
# Re-empaquetar
cd ../lambda/prepare_prompt
zip -r ../prepare_prompt.zip .

# Aplicar cambio
cd ../../terraform
terraform apply -target=module.lambda.aws_lambda_function.prepare_prompt
```

### Actualizar Variables

```bash
# Editar terraform.tfvars
nano terraform.tfvars

# Aplicar cambios
terraform apply
```

### Ver Estado Actual

```bash
terraform show
```

### Formatear Código

```bash
terraform fmt -recursive
```

### Validar Configuración

```bash
terraform validate
```

## Limpieza Completa

```bash
# CUIDADO: Esto elimina TODA la infraestructura

# Vaciar bucket primero
aws s3 rm s3://br-videotomd --recursive

# Destruir con Terraform
terraform destroy

# O usar script
./deploy.sh destroy
```

## Siguientes Pasos

1. **Lee la documentación completa**: `README.md`
2. **Entiende la arquitectura**: `ARCHITECTURE.md`
3. **Configura alarmas**: CloudWatch para monitoreo
4. **Implementa CI/CD**: GitHub Actions o GitLab CI para deploys
5. **Replica en otros ambientes**: Dev, Staging usando workspaces

## Soporte

- Documentación completa: `README.md`
- Arquitectura detallada: `ARCHITECTURE.md`
- Guía de migración: `MIGRATION.md`
- Issues: Reportar en repositorio del proyecto

---

¡Infraestructura como Código lista en minutos! 🚀
