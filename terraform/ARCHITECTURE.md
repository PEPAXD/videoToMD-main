# Arquitectura Detallada - br-videoToMD

## Diagrama de Flujo Completo

```
┌─────────────────────────────────────────────────────────────────────────┐
│                          INICIO DEL PIPELINE                             │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                    Usuario sube video.mp4 a S3
                                    │
                                    v
┌─────────────────────────────────────────────────────────────────────────┐
│  S3 BUCKET: br-videotomd                                                 │
│  ├── videos/video.mp4  ← TRIGGER (EventBridge detecta Object Created)   │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                                    v
┌─────────────────────────────────────────────────────────────────────────┐
│  EVENTBRIDGE RULE: br-videotomd-s3-trigger                               │
│  Event Pattern:                                                          │
│    source: aws.s3                                                        │
│    detail-type: Object Created                                           │
│    bucket: br-videotomd                                                  │
│    prefix: videos/                                                       │
│                                                                          │
│  Input Transform:                                                        │
│    videoUri: s3://br-videotomd/videos/video.mp4                         │
│    jobId: job-<event-id>                                                │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                                    v
┌─────────────────────────────────────────────────────────────────────────┐
│  STEP FUNCTION: br-videotomd-pipeline                                    │
│  Role: br-videotomd-sfn-role                                             │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
        ┌───────────────────────────┴───────────────────────────┐
        │                                                       │
        v                                                       │
┌───────────────────────────┐                                  │
│ STEP 1: StartMediaConvert │                                  │
│ AWS SDK Direct Integration│                                  │
│ Creates job:              │                                  │
│   Input: s3://.../video   │                                  │
│   Output: s3://.../audio  │                                  │
│   Format: MP3, 128kbps    │                                  │
└───────────────────────────┘                                  │
        │                                                       │
        v                                                       │
┌───────────────────────────┐                                  │
│ STEP 2: WaitMediaConvert  │                                  │
│ Wait: 30 seconds          │                                  │
└───────────────────────────┘                                  │
        │                                                       │
        v                                                       │
┌───────────────────────────┐                                  │
│ STEP 3: CheckMediaConvert │                                  │
│ GetJob status             │                                  │
└───────────────────────────┘                                  │
        │                                                       │
        v                                                       │
┌───────────────────────────┐                                  │
│ CHOICE: IsMediaConvert    │                                  │
│         Done?             │                                  │
│  ├─ COMPLETE → Next       │                                  │
│  ├─ ERROR → HandleError   │                                  │
│  └─ Other → Wait again    │ ← Loop                           │
└───────────────────────────┘                                  │
        │                                                       │
        v (COMPLETE)                                            │
┌───────────────────────────┐                                  │
│ STEP 4: GetAudioUri       │                                  │
│ S3 ListObjectsV2          │                                  │
│ Finds: audio.mp3          │                                  │
└───────────────────────────┘                                  │
        │                                                       │
        v                                                       │
┌───────────────────────────────────────────────────────┐      │
│ STEP 5: StartTranscribe                               │      │
│ AWS SDK Direct Integration                            │      │
│ Parameters:                                           │      │
│   JobName: br-videotomd-{jobId}                      │      │
│   LanguageCode: es-US                                 │      │
│   MediaFileUri: s3://.../audio.mp3                   │      │
│   OutputBucket: br-videotomd                         │      │
│   OutputKey: temp/transcribe/{jobId}/transcript.json │      │
│   Settings:                                           │      │
│     ShowSpeakerLabels: true                          │      │
│     MaxSpeakerLabels: 5                              │      │
└───────────────────────────────────────────────────────┘      │
        │                                                       │
        v                                                       │
┌───────────────────────────┐                                  │
│ STEP 6: WaitTranscribe    │                                  │
│ Wait: 60 seconds          │                                  │
└───────────────────────────┘                                  │
        │                                                       │
        v                                                       │
┌───────────────────────────┐                                  │
│ STEP 7: CheckTranscribe   │                                  │
│ GetTranscriptionJob       │                                  │
└───────────────────────────┘                                  │
        │                                                       │
        v                                                       │
┌───────────────────────────┐                                  │
│ CHOICE: IsTranscribeDone? │                                  │
│  ├─ COMPLETED → Next      │                                  │
│  ├─ FAILED → HandleError  │                                  │
│  └─ Other → Wait again    │ ← Loop                           │
└───────────────────────────┘                                  │
        │                                                       │
        v (COMPLETED)                                           │
┌───────────────────────────┐                                  │
│ STEP 8: GetTranscriptUri  │                                  │
│ Extract transcript URI    │                                  │
└───────────────────────────┘                                  │
        │                                                       │
        v                                                       │
┌─────────────────────────────────────────────────────────┐    │
│ STEP 9: PreparePrompt (LAMBDA)                          │    │
│ Function: br-videotomd-prepare-prompt                   │    │
│ Runtime: Python 3.12                                    │    │
│ Timeout: 30s                                            │    │
│ Memory: 256 MB                                          │    │
│                                                         │    │
│ Acciones:                                               │    │
│  1. Lee transcript.json desde S3                        │    │
│  2. Parsea contenido y speaker labels                   │    │
│  3. Construye prompt estructurado para Claude           │    │
│  4. Retorna: { "prompt": "..." }                        │    │
└─────────────────────────────────────────────────────────┘    │
        │                                                       │
        v                                                       │
┌─────────────────────────────────────────────────────────┐    │
│ STEP 10: InvokeBedrock                                  │    │
│ AWS SDK: bedrock:invokeModel                            │    │
│ Model: us.anthropic.claude-sonnet-4-5-20250929-v1:0    │    │
│ Parameters:                                             │    │
│   anthropic_version: bedrock-2023-05-31                 │    │
│   max_tokens: 32768                                     │    │
│   messages:                                             │    │
│     - role: user                                        │    │
│       content: {prompt from Lambda}                     │    │
│                                                         │    │
│ Retry Policy:                                           │    │
│   Errors: ThrottlingException, ServiceUnavailable       │    │
│   Max Attempts: 3                                       │    │
│   Interval: 15s                                         │    │
│   Backoff: 2x                                           │    │
│                                                         │    │
│ Output: { "markdown": "# Título\n..." }                 │    │
└─────────────────────────────────────────────────────────┘    │
        │                                                       │
        v                                                       │
┌─────────────────────────────────────────────────────────┐    │
│ STEP 11: GenerateMarkdown (LAMBDA)                      │    │
│ Function: br-videotomd-generate-markdown                │    │
│ Runtime: Python 3.12                                    │    │
│ Timeout: 60s                                            │    │
│ Memory: 256 MB                                          │    │
│                                                         │    │
│ Input:                                                  │    │
│   markdown: {contenido MD de Bedrock}                   │    │
│   original_key: s3://.../videos/video.mp4               │    │
│   job_name: job-xxx                                     │    │
│                                                         │    │
│ Acciones:                                               │    │
│  1. Extrae nombre del video                             │    │
│  2. Escribe markdown a:                                 │    │
│     s3://br-videotomd/output/video.md                   │    │
│  3. Retorna metadata del archivo                        │    │
└─────────────────────────────────────────────────────────┘    │
        │                                                       │
        v                                                       │
┌─────────────────────────────────────────────────────────┐    │
│                    PIPELINE COMPLETO                     │    │
│  Output en S3: output/video.md                          │    │
└─────────────────────────────────────────────────────────┘    │
                                                               │
                    ERROR EN CUALQUIER PASO?                   │
                            │                                  │
                            v                                  │
┌─────────────────────────────────────────────────────────┐    │
│ HandleError (FAIL STATE)                                │    │
│ Error: PipelineError                                    │    │
│ Cause: Pipeline execution failed                        │    │
│ (Logs disponibles en CloudWatch)                        │    │
└─────────────────────────────────────────────────────────┘    │
                                                               │
                                                               │
                    CATCH EN CADA STEP ────────────────────────┘
```

## Componentes Detallados

### 1. S3 Bucket (Almacenamiento Unificado)

**Nombre**: `br-videotomd`

**Estructura**:
```
br-videotomd/
├── videos/              # Input (trigger del pipeline)
├── temp/
│   ├── audio/          # Archivos temporales de audio (TTL: 7 días)
│   └── transcribe/     # Transcripciones temporales (TTL: 7 días)
└── output/             # Markdown final (permanente)
```

**Características**:
- Versionado: Habilitado
- Encriptación: AES-256 (AWS Managed)
- Public Access: Bloqueado
- EventBridge: Habilitado
- Lifecycle: Elimina archivos en `temp/` después de 7 días

### 2. EventBridge Rule (Trigger Automático)

**Nombre**: `br-videotomd-s3-trigger`

**Event Pattern**:
```json
{
  "source": ["aws.s3"],
  "detail-type": ["Object Created"],
  "detail": {
    "bucket": {"name": ["br-videotomd"]},
    "object": {"key": [{"prefix": "videos/"}]}
  }
}
```

**Input Transform**:
- Extrae: `bucket`, `key`, `id` del evento
- Construye input para Step Function:
  ```json
  {
    "videoUri": "s3://bucket/key",
    "jobId": "job-<event-id>"
  }
  ```

### 3. IAM Roles y Permisos

#### Lambda Role (`br-videotomd-lambda-role`)

**Trust Policy**: `lambda.amazonaws.com`

**Permisos**:
- S3: `GetObject`, `PutObject`, `ListBucket` en bucket principal
- Transcribe: `StartTranscriptionJob`, `GetTranscriptionJob`
- Bedrock: `InvokeModel` en modelos Claude
- MediaConvert: `CreateJob`, `GetJob`, `DescribeEndpoints`
- IAM: `PassRole` para MediaConvert role
- CloudWatch Logs: Escritura (AWS Managed Policy)

#### Step Functions Role (`br-videotomd-sfn-role`)

**Trust Policy**: `states.amazonaws.com`

**Permisos**:
- Lambda: `InvokeFunction` en ambas funciones
- Bedrock: `InvokeModel` en modelos Claude
- MediaConvert: `CreateJob`, `GetJob`, `DescribeEndpoints`
- Transcribe: `StartTranscriptionJob`, `GetTranscriptionJob`
- S3: `GetObject`, `PutObject`, `ListBucket` en bucket principal
- IAM: `PassRole` para MediaConvert (con condición)
- EventBridge: `PutTargets`, `PutRule`, `DescribeRule` para integración síncrona

#### MediaConvert Role (`br-videotomd-mediaconvert-role`)

**Trust Policy**: `mediaconvert.amazonaws.com`

**Permisos**:
- S3: `GetObject`, `PutObject` en bucket principal

#### EventBridge Role (`br-videotomd-eventbridge-role`)

**Trust Policy**: `events.amazonaws.com`

**Permisos**:
- Step Functions: `StartExecution` en pipeline state machine

### 4. Lambda Functions

#### Function 1: `br-videotomd-prepare-prompt`

**Propósito**: Leer transcripción de S3 y preparar prompt para Bedrock

**Configuración**:
- Runtime: Python 3.12
- Handler: `handler.lambda_handler`
- Timeout: 30 segundos
- Memory: 256 MB

**Input** (desde Step Function):
```json
{
  "transcribeStatus": {
    "transcriptUri": "https://..."
  },
  "jobId": "job-xxx",
  ...
}
```

**Proceso**:
1. Extrae `transcriptUri` del input
2. Descarga transcript JSON desde S3
3. Parsea `results.transcripts[0].transcript`
4. Opcionalmente procesa `speaker_labels` para diarización
5. Construye prompt estructurado para Claude
6. Retorna `{"prompt": "..."}`

**Output**:
```json
{
  "prompt": "Transcribe el siguiente contenido a markdown:\n\n[Transcript aquí]"
}
```

#### Function 2: `br-videotomd-generate-markdown`

**Propósito**: Guardar markdown generado por Bedrock en S3

**Configuración**:
- Runtime: Python 3.12
- Handler: `handler.lambda_handler`
- Timeout: 60 segundos
- Memory: 256 MB

**Input** (desde Step Function):
```json
{
  "markdown": "# Título\n\nContenido...",
  "original_key": "s3://br-videotomd/videos/video.mp4",
  "job_name": "job-xxx"
}
```

**Proceso**:
1. Recibe markdown de Bedrock
2. Extrae nombre del video del `original_key`
3. Construye path de salida: `output/{video-name}.md`
4. Escribe markdown a S3
5. Retorna metadata (S3 URI, tamaño, etc.)

**Output**:
```json
{
  "output_uri": "s3://br-videotomd/output/video.md",
  "size_bytes": 12345
}
```

### 5. Step Functions State Machine

**Nombre**: `br-videotomd-pipeline`

**Tipo**: Standard (no Express)

**Logging**: ERROR level a CloudWatch

**Estados Totales**: 13

#### Integraciones Directas (AWS SDK)

La Step Function usa integraciones directas sin Lambda para:

1. **MediaConvert**:
   - `aws-sdk:mediaconvert:createJob`
   - `aws-sdk:mediaconvert:getJob`

2. **Transcribe**:
   - `aws-sdk:transcribe:startTranscriptionJob`
   - `aws-sdk:transcribe:getTranscriptionJob`

3. **Bedrock**:
   - `bedrock:invokeModel`

4. **S3**:
   - `aws-sdk:s3:listObjectsV2`

**Ventajas**:
- Menos código Lambda
- Menor latencia
- Menor costo
- Más fácil de mantener

#### Manejo de Errores

**Estrategia global**: Cada tarea tiene `Catch` que dirige a `HandleError`

**Reintentos configurados**:

- **Lambda**:
  - Errores: `Lambda.ServiceException`
  - Max Attempts: 2-3
  - Interval: 5s
  - Backoff: 2x

- **Bedrock**:
  - Errores: `Bedrock.ThrottlingException`, `Bedrock.ServiceUnavailableException`
  - Max Attempts: 3
  - Interval: 15s
  - Backoff: 2x

#### Polling Pattern

Para MediaConvert y Transcribe:
```
Start Job → Wait (30s/60s) → Check Status → Choice:
                                                ├─ COMPLETE → Continue
                                                ├─ FAILED → Error
                                                └─ Other → Wait again (loop)
```

### 6. Amazon Transcribe Configuration

**Settings**:
```json
{
  "LanguageCode": "es-US",
  "ShowSpeakerLabels": true,
  "MaxSpeakerLabels": 5
}
```

**Output Format**: JSON con estructura:
```json
{
  "jobName": "...",
  "accountId": "...",
  "results": {
    "transcripts": [
      {"transcript": "texto completo..."}
    ],
    "speaker_labels": {
      "speakers": 5,
      "segments": [...]
    },
    "items": [...]
  }
}
```

### 7. Amazon Bedrock (Claude)

**Modelo Default**: `us.anthropic.claude-sonnet-4-5-20250929-v1:0`

**Alternativas soportadas**:
- `anthropic.claude-3-5-sonnet-20240620-v1:0`
- `anthropic.claude-3-haiku-20240307-v1:0`

**Request Format**:
```json
{
  "anthropic_version": "bedrock-2023-05-31",
  "max_tokens": 32768,
  "messages": [
    {
      "role": "user",
      "content": "<prompt preparado por Lambda>"
    }
  ]
}
```

**Response Format**:
```json
{
  "id": "msg_xxx",
  "type": "message",
  "role": "assistant",
  "content": [
    {
      "type": "text",
      "text": "# Markdown estructurado..."
    }
  ],
  "model": "...",
  "stop_reason": "end_turn",
  "usage": {...}
}
```

### 8. AWS MediaConvert Configuration

**Job Settings**:
```json
{
  "Role": "arn:aws:iam::...:role/br-videotomd-mediaconvert-role",
  "Settings": {
    "Inputs": [{
      "FileInput": "s3://bucket/videos/video.mp4",
      "AudioSelectors": {"Audio Selector 1": {"DefaultSelection": "DEFAULT"}}
    }],
    "OutputGroups": [{
      "Name": "Audio Output",
      "OutputGroupSettings": {
        "Type": "FILE_GROUP_SETTINGS",
        "FileGroupSettings": {
          "Destination": "s3://bucket/temp/audio/{jobId}/"
        }
      },
      "Outputs": [{
        "NameModifier": "audio",
        "AudioDescriptions": [{
          "CodecSettings": {
            "Codec": "MP3",
            "Mp3Settings": {
              "Bitrate": 128000,
              "Channels": 2,
              "RateControlMode": "CBR",
              "SampleRate": 44100
            }
          }
        }],
        "ContainerSettings": {"Container": "RAW"}
      }]
    }]
  }
}
```

## Flujo de Datos Completo

### Input
```
video.mp4 (cualquier formato soportado por MediaConvert)
```

### Transformaciones

1. **MediaConvert**: `video.mp4` → `audio.mp3` (128kbps, stereo, 44.1kHz)
2. **Transcribe**: `audio.mp3` → `transcript.json` (texto + speaker labels)
3. **Lambda PreparePrompt**: `transcript.json` → `prompt.txt` (prompt estructurado)
4. **Bedrock**: `prompt.txt` → `markdown.md` (contenido estructurado)
5. **Lambda GenerateMarkdown**: `markdown.md` → `s3://output/video.md`

### Output
```
video.md (Markdown estructurado con formato profesional)
```

## Tiempos Estimados por Paso

| Paso | Tiempo Aproximado |
|------|-------------------|
| Upload a S3 | Depende de conexión |
| EventBridge trigger | < 1 segundo |
| StartMediaConvert | < 5 segundos |
| WaitMediaConvert | 30s - 5min (depende de video) |
| StartTranscribe | < 5 segundos |
| WaitTranscribe | 1min - 15min (depende de audio) |
| PreparePrompt Lambda | < 5 segundos |
| InvokeBedrock | 10s - 60s (depende de tokens) |
| GenerateMarkdown Lambda | < 5 segundos |
| **TOTAL** | **2min - 20min típicamente** |

## Monitoreo y Observabilidad

### CloudWatch Logs

**Grupos de logs creados**:
- `/aws/lambda/br-videotomd-prepare-prompt`
- `/aws/lambda/br-videotomd-generate-markdown`
- `/aws/stepfunctions/br-videotomd-pipeline`

**Retención**: 7 días

### Métricas Disponibles

**Step Functions**:
- `ExecutionsFailed`
- `ExecutionsSucceeded`
- `ExecutionTime`

**Lambda**:
- `Invocations`
- `Errors`
- `Duration`
- `ConcurrentExecutions`

**S3**:
- `NumberOfObjects`
- `BucketSizeBytes`

### Alarmas Recomendadas

```hcl
# Ejemplo de alarma (no incluida por defecto)
resource "aws_cloudwatch_metric_alarm" "pipeline_failures" {
  alarm_name          = "br-videotomd-pipeline-failures"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "ExecutionsFailed"
  namespace           = "AWS/States"
  period              = "300"
  statistic           = "Sum"
  threshold           = "1"
  alarm_description   = "Alerta cuando el pipeline falla"

  dimensions = {
    StateMachineArn = aws_sfn_state_machine.pipeline.arn
  }
}
```

## Dependencias entre Módulos

```
main.tf
  │
  ├─> storage (S3) [independiente]
  │
  ├─> iam (roles)
  │    └─> requiere: storage.bucket_name
  │    └─> requiere: lambda.function_arns (circular, usar depends_on)
  │    └─> requiere: stepfunctions.state_machine_arn (circular)
  │
  ├─> lambda
  │    └─> requiere: iam.lambda_role_arn
  │    └─> requiere: storage.bucket_name
  │
  ├─> stepfunctions
  │    └─> requiere: iam.sfn_role_arn
  │    └─> requiere: iam.mediaconvert_role_arn
  │    └─> requiere: storage.bucket_name
  │    └─> requiere: lambda.prepare_prompt_arn
  │    └─> requiere: lambda.generate_markdown_arn
  │
  └─> eventbridge
       └─> requiere: storage.bucket_name
       └─> requiere: stepfunctions.state_machine_arn
       └─> requiere: iam.eventbridge_role_arn
```

**Nota**: Las dependencias circulares entre IAM y otros módulos se resuelven usando outputs opcionales o `depends_on`.

## Escalabilidad

### Límites y Cuotas

| Recurso | Límite Default | Límite Solicitado |
|---------|---------------|-------------------|
| Step Functions (ejecuciones concurrentes) | 1,000 | Aumentable |
| Lambda (concurrencia) | 1,000 | Aumentable |
| Transcribe (jobs concurrentes) | 100 | Aumentable |
| Bedrock (TPS) | Variable por modelo | Aumentable |
| MediaConvert (jobs concurrentes) | 10-100 | Aumentable |

### Optimizaciones Posibles

1. **Batch Processing**: Agrupar múltiples videos
2. **Parallel Invocations**: Procesar múltiples videos en paralelo
3. **Reserved Concurrency**: Lambda para workloads predecibles
4. **S3 Intelligent-Tiering**: Reducir costos de almacenamiento
5. **Caching**: Reutilizar transcripciones si el video no cambia

## Extensiones Futuras

### Posibles Mejoras

1. **DynamoDB Table**: Rastrear estado de cada video
2. **SNS Notifications**: Alertas cuando pipeline complete/falle
3. **API Gateway + Lambda**: API REST para consultar estado
4. **SQS Dead Letter Queue**: Para reintentar fallos
5. **CloudFront**: Distribuir markdown generado
6. **Glue/Athena**: Analytics sobre transcripciones
7. **Step Functions Express**: Para videos pequeños (< 5min)

---

Documento generado el 2026-02-15 | Versión: 1.0
