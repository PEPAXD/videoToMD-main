# br-videoToMD - Infraestructura como Código

Pipeline serverless en AWS que convierte videos a documentos Markdown estructurados usando IA.

## Arquitectura

```
┌─────────────┐
│   Usuario   │
│ Sube video  │
└──────┬──────┘
       │
       v
┌──────────────────────────────────────────────────────────────┐
│                        S3 Bucket                              │
│  videos/          -> Videos de entrada (trigger)              │
│  temp/audio/      -> Audio extraído por MediaConvert          │
│  temp/transcribe/ -> Transcripciones JSON                     │
│  output/          -> Markdown final                           │
└──────┬───────────────────────────────────────────────────────┘
       │
       v (EventBridge detecta Object Created)
┌──────────────────────────────────────────────────────────────┐
│              Step Functions State Machine                     │
├──────────────────────────────────────────────────────────────┤
│  1. StartMediaConvert   -> Extrae audio del video            │
│  2. WaitMediaConvert    -> Polling hasta que complete         │
│  3. GetAudioUri         -> Obtiene URI del audio              │
│  4. StartTranscribe     -> Transcribe audio a texto           │
│  5. WaitTranscribe      -> Polling hasta que complete         │
│  6. PreparePrompt       -> Lambda lee transcript y prepara    │
│  7. InvokeBedrock       -> Claude estructura contenido        │
│  8. GenerateMarkdown    -> Lambda guarda MD en S3             │
└──────────────────────────────────────────────────────────────┘
       │
       v
┌──────────────────────────────────────────────────────────────┐
│              Resultado: Markdown en S3                        │
└──────────────────────────────────────────────────────────────┘
```

## Recursos Creados

| Tipo de Recurso | Nombre | Propósito |
|-----------------|--------|-----------|
| **S3 Bucket** | `br-videotomd` | Almacenamiento unificado para entrada/salida |
| **Step Function** | `br-videotomd-pipeline` | Orquestación del pipeline completo |
| **Lambda** | `br-videotomd-prepare-prompt` | Preparar prompt para Bedrock desde transcript |
| **Lambda** | `br-videotomd-generate-markdown` | Guardar markdown final en S3 |
| **IAM Role** | `br-videotomd-lambda-role` | Permisos para funciones Lambda |
| **IAM Role** | `br-videotomd-sfn-role` | Permisos para Step Functions |
| **IAM Role** | `br-videotomd-mediaconvert-role` | Permisos para MediaConvert |
| **IAM Role** | `br-videotomd-eventbridge-role` | Permisos para EventBridge |
| **EventBridge Rule** | `br-videotomd-s3-trigger` | Detecta uploads en S3 videos/ |
| **CloudWatch Logs** | Múltiples grupos | Logs de Lambda y Step Functions |

## Prerequisitos

### Herramientas Requeridas

- **Terraform** >= 1.0
- **AWS CLI** >= 2.0 configurado con credenciales
- **Python** 3.12 (para desarrollo de Lambdas)
- **zip** (para empaquetar código Lambda)

### Permisos AWS Necesarios

El usuario/rol que ejecuta Terraform necesita permisos para:

- IAM (crear roles y políticas)
- Lambda (crear funciones)
- Step Functions (crear state machines)
- S3 (crear buckets)
- EventBridge (crear rules)
- CloudWatch Logs (crear log groups)
- MediaConvert (usado por Step Functions)
- Transcribe (usado por Step Functions)
- Bedrock (invocar modelos Claude)

### Acceso a Amazon Bedrock

Debes habilitar acceso a los modelos de Claude en Amazon Bedrock:

1. Ve a AWS Console -> Amazon Bedrock -> Model access
2. Habilita: `Claude 3.5 Sonnet` o `Claude 4.5 Sonnet`
3. Región: **us-east-1** (o ajusta en variables)

## Preparación del Código Lambda

Antes de desplegar, debes empaquetar el código de las funciones Lambda:

```bash
# Desde la raíz del proyecto
cd lambda

# Empaquetar prepare-prompt
cd prepare_prompt
zip -r ../prepare_prompt.zip .
cd ..

# Empaquetar generate-markdown
cd generate_markdown
zip -r ../generate_markdown.zip .
cd ..
```

**Nota**: Los archivos ZIP deben estar en la carpeta `lambda/` en la raíz del proyecto.

## Despliegue

### 1. Configurar Variables

Copia el archivo de ejemplo y ajusta los valores:

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Edita `terraform.tfvars`:

```hcl
project_name = "br-videotomd"
aws_region   = "us-east-1"
environment  = "prod"

# Modelo de Bedrock
bedrock_model_id = "us.anthropic.claude-sonnet-4-5-20250929-v1:0"

# Configuración Transcribe
transcribe_language     = "es-US"
transcribe_max_speakers = 5

# S3 Trigger
s3_trigger_prefix = "videos/"
```

### 2. Inicializar Terraform

```bash
terraform init
```

### 3. Revisar Plan

```bash
terraform plan
```

Esto mostrará todos los recursos que se crearán.

### 4. Aplicar Infraestructura

```bash
terraform apply
```

Confirma con `yes` cuando se solicite.

### 5. Verificar Despliegue

Terraform mostrará los outputs importantes:

```
Outputs:

bucket_name = "br-videotomd"
state_machine_arn = "arn:aws:states:us-east-1:590184138110:stateMachine:br-videotomd-pipeline"
video_upload_path = "s3://br-videotomd/videos/"
state_machine_console_url = "https://console.aws.amazon.com/states/..."
```

## Uso del Pipeline

### Subir un Video

```bash
aws s3 cp mi-video.mp4 s3://br-videotomd/videos/
```

### Monitorear Ejecución

1. **AWS Console**: Abre el URL de `state_machine_console_url` del output
2. **AWS CLI**:
   ```bash
   aws stepfunctions list-executions \
     --state-machine-arn <ARN_DE_OUTPUT> \
     --max-results 5
   ```

### Ver Resultado

El markdown se guardará en:

```
s3://br-videotomd/output/<nombre-del-video>.md
```

Descargarlo:

```bash
aws s3 cp s3://br-videotomd/output/mi-video.md ./resultado.md
```

## Estructura del Bucket S3

```
br-videotomd/
├── videos/              # Sube videos aquí (trigger automático)
│   └── mi-video.mp4
│
├── temp/
│   ├── audio/           # Audio extraído por MediaConvert
│   │   └── job-xyz/
│   │       └── audio.mp3
│   │
│   └── transcribe/      # Transcripciones de Transcribe
│       └── job-xyz/
│           └── transcript.json
│
└── output/              # Markdown final
    └── mi-video.md
```

**Nota**: Los archivos en `temp/` se eliminan automáticamente después de 7 días (Lifecycle Policy).

## Módulos Terraform

### modules/iam

Define todos los roles IAM y políticas:

- `lambda-role`: Permisos para funciones Lambda
- `sfn-role`: Permisos para Step Functions
- `mediaconvert-role`: Permisos para MediaConvert
- `eventbridge-role`: Permisos para EventBridge

**Principio de mínimo privilegio**: Cada rol solo tiene permisos necesarios para su función.

### modules/storage

Gestiona el bucket S3 unificado:

- Versionado habilitado
- Encriptación AES-256
- Block Public Access
- EventBridge notifications habilitadas
- Lifecycle rules para archivos temporales

### modules/lambda

Define las funciones Lambda:

- **prepare-prompt**: Lee transcripción de S3, construye prompt para Bedrock
- **generate-markdown**: Recibe markdown de Bedrock, escribe a S3

**Configuración**:
- Runtime: Python 3.12
- Timeout: 30s (prepare), 60s (generate)
- Memory: 256 MB

### modules/stepfunctions

Define la state machine completa del pipeline:

- Integración directa con MediaConvert (AWS SDK)
- Integración directa con Transcribe (AWS SDK)
- Integración directa con Bedrock (InvokeModel)
- Manejo de errores con reintentos
- Logging a CloudWatch

### modules/eventbridge

Configura el trigger automático:

- Detecta eventos `Object Created` en S3
- Filtra por prefijo `videos/`
- Invoca Step Function con input transformado

## Variables Principales

| Variable | Descripción | Valor por Defecto |
|----------|-------------|-------------------|
| `project_name` | Prefijo para todos los recursos | `br-videotomd` |
| `aws_region` | Región de AWS | `us-east-1` |
| `bedrock_model_id` | Modelo Claude en Bedrock | `us.anthropic.claude-sonnet-4-5-20250929-v1:0` |
| `transcribe_language` | Idioma para Transcribe | `es-US` |
| `transcribe_max_speakers` | Speakers para diarización | `5` |
| `lambda_memory_size` | Memoria Lambda (MB) | `256` |
| `s3_trigger_prefix` | Prefijo S3 para trigger | `videos/` |

## Costos Estimados

**Factores de costo**:

1. **Amazon Transcribe**: ~$0.024/minuto de audio
2. **Amazon Bedrock (Claude)**: Variable según modelo y tokens
   - Claude 3.5 Sonnet: ~$3/$15 por 1M tokens (input/output)
   - Claude 4.5 Sonnet: ~$4.5/$22.5 por 1M tokens
3. **AWS MediaConvert**: ~$0.015/minuto de video (SD)
4. **Step Functions**: $0.025 por 1000 transiciones
5. **Lambda**: Incluido en Free Tier para uso moderado
6. **S3**: $0.023/GB almacenamiento

**Estimación por video de 10 minutos**:
- MediaConvert: $0.15
- Transcribe: $0.24
- Bedrock: $0.10-0.50 (depende de longitud del transcript)
- Step Functions: $0.01
- **Total aproximado**: $0.50-1.00 por video

## Troubleshooting

### Error: "No such file or directory: prepare_prompt.zip"

Empaqueta el código Lambda antes de desplegar:

```bash
cd lambda/prepare_prompt
zip -r ../prepare_prompt.zip .
```

### Error: Bedrock "AccessDeniedException"

Habilita acceso al modelo en Amazon Bedrock:

1. AWS Console -> Bedrock -> Model access
2. Selecciona Claude models
3. Request access / Enable

### Error: MediaConvert "Role cannot be assumed"

Verifica que el rol `br-videotomd-mediaconvert-role` tiene trust policy correcta. Terraform lo crea automáticamente, pero puede tardar unos segundos en propagarse.

### Pipeline falla en CheckTranscribe

Revisa CloudWatch Logs del Step Function:

```bash
aws logs tail /aws/stepfunctions/br-videotomd-pipeline --follow
```

### Resultado vacío en S3

Verifica logs de Lambda `generate-markdown`:

```bash
aws logs tail /aws/lambda/br-videotomd-generate-markdown --follow
```

## Limpieza / Destrucción

### Eliminar todos los recursos

```bash
terraform destroy
```

**IMPORTANTE**: Terraform intentará eliminar el bucket S3. Si contiene objetos, fallará. Para forzar:

```bash
# Vaciar bucket primero
aws s3 rm s3://br-videotomd --recursive

# Luego destruir
terraform destroy
```

### Eliminar solo recursos específicos

```bash
terraform destroy -target=module.eventbridge
terraform destroy -target=module.lambda
```

## Personalización

### Cambiar modelo de Bedrock

Edita `terraform.tfvars`:

```hcl
bedrock_model_id = "anthropic.claude-3-haiku-20240307-v1:0"  # Más económico
```

Aplica cambios:

```bash
terraform apply
```

### Cambiar prefijo de trigger

Para disparar desde otra carpeta:

```hcl
s3_trigger_prefix = "input-videos/"
```

### Agregar más funciones Lambda

1. Crea nueva función en `modules/lambda/main.tf`
2. Agrega al output `function_arns`
3. Referencia en Step Function definition

## Seguridad

### Prácticas Implementadas

- Block Public Access en S3
- Encriptación en reposo (S3, CloudWatch Logs)
- Principio de mínimo privilegio en IAM
- No hay credenciales hardcodeadas
- Logs con retención de 7 días

### Recomendaciones Adicionales

1. **VPC Endpoints**: Para producción, usa VPC endpoints para S3, Lambda, etc.
2. **KMS**: Usa KMS en lugar de AWS Managed Keys
3. **Secrets Manager**: Para cualquier credential futura
4. **CloudTrail**: Auditoría de todas las llamadas API

## Migración desde Infraestructura Manual

Si ya tienes recursos creados manualmente, puedes importarlos:

```bash
# Importar bucket existente
terraform import module.storage.aws_s3_bucket.main br-videotomd

# Importar Lambda
terraform import module.lambda.aws_lambda_function.prepare_prompt br-videotomd-prepare-prompt

# Importar Step Function
terraform import module.stepfunctions.aws_sfn_state_machine.pipeline br-videotomd-pipeline
```

## Contribución

Para modificar la infraestructura:

1. Crea branch: `git checkout -b feature/nueva-funcionalidad`
2. Modifica Terraform
3. Prueba: `terraform plan`
4. Commit: `git commit -m "Add: nueva funcionalidad"`
5. Pull request

## Soporte

- **Documentación AWS**: [Step Functions](https://docs.aws.amazon.com/step-functions/), [Bedrock](https://docs.aws.amazon.com/bedrock/)
- **Issues**: Reporta problemas en el repositorio del proyecto
- **Logs**: Revisa CloudWatch Logs para debugging

## Licencia

Proyecto interno. Todos los derechos reservados.

---

Generado con [Claude Code](https://claude.com/claude-code) - Infraestructura como Código
