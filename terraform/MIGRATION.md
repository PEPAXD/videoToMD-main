# Guía de Migración - Infraestructura Manual a Terraform

## Resumen

Este documento compara la infraestructura actual (creada manualmente) con la infraestructura codificada en Terraform, y proporciona guía para la migración.

## Comparación de Recursos

### S3 Bucket

| Aspecto | Manual | Terraform |
|---------|--------|-----------|
| **Nombre** | `br-videotomd` | `br-videotomd` (configurable) |
| **Versionado** | No documentado | Habilitado |
| **Encriptación** | Default | AES-256 explícito |
| **Public Access** | No documentado | Bloqueado |
| **Lifecycle** | No configurado | Elimina temp/ después 7 días |
| **EventBridge** | Habilitado | Habilitado |

**Recomendación**: El Terraform agrega mejores prácticas (versionado, lifecycle).

### IAM Roles

#### Lambda Role

**Manual**: `br-videotomd-lambda-role`
- Políticas inline: 3 (`LambdaPermissions`, `br-videotomd-permissions`, `br-videotomd-lambda-permissions`)
- Políticas AWS: `AWSLambdaBasicExecutionRole`
- **Problema**: Políticas duplicadas con permisos similares

**Terraform**: `br-videotomd-lambda-role`
- Políticas inline: 1 (consolidada)
- Políticas AWS: `AWSLambdaBasicExecutionRole`
- **Mejora**: Permisos consolidados, más limpio

**Diferencias notables**:
```diff
Manual:
  - Múltiples buckets referenciados (br-videotomd-input, br-videotomd-transcripts, br-videotomd-output)
  - Permisos duplicados entre políticas

Terraform:
  + Un solo bucket unificado (br-videotomd)
  + Permisos consolidados
  + Más fácil de mantener
```

#### Step Functions Role

**Manual**: `br-videotomd-sfn-role`
- Políticas inline: 3 (`br-videotomd-sfn-permissions`, `invoke-lambdas`, `StepFunctionsPermissions`)
- **Problema**: Referencias a funciones Lambda que no existen (start-mediaconvert, check-mediaconvert, etc.)

**Terraform**: `br-videotomd-sfn-role`
- Políticas inline: 1 (consolidada)
- **Mejora**: Solo permisos necesarios, referencias correctas

**Diferencias notables**:
```diff
Manual:
  - Referencias a 6 funciones Lambda (algunas no existen)
  - Permisos para Lambdas de mediaconvert/transcribe obsoletas

Terraform:
  + Referencias solo a 2 funciones Lambda reales
  + Usa integraciones directas AWS SDK (sin Lambda intermedias)
  + Más eficiente y económico
```

#### MediaConvert Role

**Manual**: `br-videotomd-mediaconvert-role`
- Políticas inline: 2
- **Problema**: Referencias a buckets separados que no existen

**Terraform**: `br-videotomd-mediaconvert-role`
- Políticas inline: 1 (consolidada)
- **Mejora**: Un solo bucket, permisos claros

#### EventBridge Role

**Manual**: `br-videotomd-eventbridge-role`
- Política inline: `start-sfn`

**Terraform**: `br-videotomd-eventbridge-role`
- Política inline: `start-sfn`
- **Sin cambios**: Misma configuración

### Lambda Functions

| Función | Manual | Terraform |
|---------|--------|-----------|
| **prepare-prompt** | Existe | Recreada con mismo código |
| **generate-markdown** | Existe | Recreada con mismo código |
| **start-transcribe** | No existe (referenciada) | No incluida (usa SDK directo) |
| **check-transcribe** | No existe (referenciada) | No incluida (usa SDK directo) |
| **process-bedrock** | No existe (referenciada) | No incluida (usa SDK directo) |
| **start-mediaconvert** | No existe (referenciada) | No incluida (usa SDK directo) |
| **check-mediaconvert** | No existe (referenciada) | No incluida (usa SDK directo) |

**Mejora en Terraform**: Elimina complejidad innecesaria usando integraciones directas de Step Functions.

### Step Functions State Machine

**Manual**: `br-videotomd-pipeline`
- Definition: Usa integraciones AWS SDK directas para MediaConvert, Transcribe, Bedrock
- Estados: 13

**Terraform**: `br-videotomd-pipeline`
- Definition: Idéntica a la manual
- Estados: 13
- **Sin cambios**: La definición actual ya es óptima

**Nota**: La state machine manual ya usa el patrón correcto (integraciones directas), por lo que Terraform mantiene la misma estructura.

### EventBridge Rule

**Manual**: `br-videotomd-s3-trigger`
- Event Pattern: Detecta Object Created en `videos/`
- Target: Step Function con input transformer

**Terraform**: `br-videotomd-s3-trigger`
- Event Pattern: Idéntico
- Target: Idéntico
- **Sin cambios**: Configuración correcta

## Problemas Identificados en la Infraestructura Manual

### 1. Referencias a Buckets Inexistentes

Las políticas IAM referencian buckets que no existen:
- `br-videotomd-input`
- `br-videotomd-transcripts`
- `br-videotomd-output`
- `br-videotomd-transcribe-output`
- `br-videotomd-audio-output`

**Realidad**: Solo existe `br-videotomd` con estructura de carpetas.

**Impacto**: Bajo (las políticas no aplican a buckets inexistentes)

**Solución en Terraform**: Usa solo `br-videotomd` y su wildcard `br-videotomd/*`

### 2. Referencias a Lambdas Inexistentes

Las políticas de Step Functions permiten invocar funciones que no existen:
- `br-videotomd-start-transcribe`
- `br-videotomd-check-transcribe`
- `br-videotomd-process-bedrock`
- `br-videotomd-start-mediaconvert`
- `br-videotomd-check-mediaconvert`

**Impacto**: Bajo (permisos extra no usados)

**Solución en Terraform**: Solo permisos para funciones reales

### 3. Políticas IAM Duplicadas

Múltiples políticas inline en el mismo rol con permisos solapados.

**Impacto**: Medio (difícil de mantener, confuso)

**Solución en Terraform**: Consolida permisos en una sola política por rol

### 4. Sin Versionado en S3

El bucket no tiene versionado habilitado.

**Impacto**: Alto (riesgo de pérdida de datos)

**Solución en Terraform**: Habilita versionado

### 5. Sin Lifecycle Policies

Archivos temporales en `temp/` no se eliminan automáticamente.

**Impacto**: Medio (costos de almacenamiento crecen)

**Solución en Terraform**: Lifecycle rule elimina archivos después de 7 días

## Estrategia de Migración

### Opción 1: Recreación Completa (Recomendado)

**Ventajas**:
- Infraestructura limpia
- Sin cruft de versiones anteriores
- Fácil de replicar en otras cuentas

**Desventajas**:
- Downtime durante migración
- Requiere re-despliegue de código Lambda

**Pasos**:

1. **Backup**:
   ```bash
   # Descargar archivos importantes de S3
   aws s3 sync s3://br-videotomd ./backup-br-videotomd

   # Exportar definición de state machine
   aws stepfunctions describe-state-machine \
     --state-machine-arn arn:aws:states:us-east-1:590184138110:stateMachine:br-videotomd-pipeline \
     > backup-statemachine.json
   ```

2. **Destruir infraestructura manual**:
   ```bash
   # Eliminar Step Function
   aws stepfunctions delete-state-machine \
     --state-machine-arn arn:aws:states:us-east-1:590184138110:stateMachine:br-videotomd-pipeline

   # Eliminar EventBridge rule
   aws events remove-targets --rule br-videotomd-s3-trigger --ids StepFunctionsTarget
   aws events delete-rule --name br-videotomd-s3-trigger

   # Eliminar Lambdas
   aws lambda delete-function --function-name br-videotomd-prepare-prompt
   aws lambda delete-function --function-name br-videotomd-generate-markdown

   # Vaciar y eliminar bucket (CUIDADO!)
   aws s3 rm s3://br-videotomd --recursive
   aws s3 rb s3://br-videotomd

   # Eliminar roles IAM
   # (Primero eliminar políticas inline, luego detach managed policies, luego rol)
   aws iam delete-role-policy --role-name br-videotomd-lambda-role --policy-name LambdaPermissions
   # ... repetir para cada política y rol
   ```

3. **Desplegar con Terraform**:
   ```bash
   cd terraform
   ./deploy.sh plan
   ./deploy.sh apply
   ```

4. **Restaurar datos (si es necesario)**:
   ```bash
   aws s3 sync ./backup-br-videotomd/output s3://br-videotomd/output
   ```

5. **Probar**:
   ```bash
   ./test-pipeline.sh video-test.mp4
   ```

### Opción 2: Importación (Más Complejo)

**Ventajas**:
- Sin downtime
- Mantiene recursos existentes

**Desventajas**:
- Complejo
- Puede requerir ajustes manuales
- Mantiene problemas de la infraestructura manual

**Pasos**:

1. **Preparar Terraform sin aplicar**:
   ```bash
   cd terraform
   terraform init
   ```

2. **Importar recursos existentes**:
   ```bash
   # S3
   terraform import module.storage.aws_s3_bucket.main br-videotomd

   # IAM Roles
   terraform import module.iam.aws_iam_role.lambda br-videotomd-lambda-role
   terraform import module.iam.aws_iam_role.stepfunctions br-videotomd-sfn-role
   terraform import module.iam.aws_iam_role.mediaconvert br-videotomd-mediaconvert-role
   terraform import module.iam.aws_iam_role.eventbridge br-videotomd-eventbridge-role

   # Lambdas
   terraform import module.lambda.aws_lambda_function.prepare_prompt br-videotomd-prepare-prompt
   terraform import module.lambda.aws_lambda_function.generate_markdown br-videotomd-generate-markdown

   # Step Function
   terraform import module.stepfunctions.aws_sfn_state_machine.pipeline br-videotomd-pipeline

   # EventBridge
   terraform import module.eventbridge.aws_cloudwatch_event_rule.s3_trigger br-videotomd-s3-trigger
   terraform import module.eventbridge.aws_cloudwatch_event_target.stepfunctions br-videotomd-s3-trigger/StepFunctionsTarget
   ```

3. **Resolver diferencias**:
   ```bash
   terraform plan
   # Revisar cambios propuestos
   # Ajustar código Terraform si es necesario
   ```

4. **Aplicar cambios incrementales**:
   ```bash
   terraform apply
   ```

**Nota**: La opción de importación es compleja debido a las diferencias entre la infraestructura manual y Terraform (especialmente las políticas IAM consolidadas).

### Opción 3: Híbrida (Migración Gradual)

1. **Desplegar Terraform en paralelo** con nombres diferentes:
   ```hcl
   # terraform.tfvars
   project_name = "br-videotomd-v2"
   ```

2. **Probar la nueva infraestructura** con videos de test

3. **Cambiar el trigger de S3** para apuntar a la nueva Step Function

4. **Eliminar infraestructura antigua** cuando todo funcione

## Checklist de Migración

### Pre-Migración

- [ ] Backup de S3 completo
- [ ] Exportar definiciones de recursos (state machine, etc.)
- [ ] Documentar configuración actual
- [ ] Notificar a usuarios sobre downtime (si aplica)

### Durante Migración

- [ ] Destruir recursos manuales (si opción 1)
- [ ] Empaquetar código Lambda
- [ ] Configurar terraform.tfvars
- [ ] Ejecutar terraform plan y revisar
- [ ] Ejecutar terraform apply
- [ ] Verificar que todos los recursos se crearon

### Post-Migración

- [ ] Probar pipeline con video de test
- [ ] Verificar logs en CloudWatch
- [ ] Restaurar datos importantes a S3 (si es necesario)
- [ ] Actualizar documentación
- [ ] Monitorear primeras ejecuciones

### Validación

- [ ] Pipeline se dispara automáticamente al subir video
- [ ] MediaConvert extrae audio correctamente
- [ ] Transcribe genera transcripción
- [ ] Bedrock genera markdown
- [ ] Markdown se guarda en S3 output/
- [ ] No hay errores en CloudWatch Logs

## Comparación de Costos

La infraestructura en Terraform no cambia los costos operativos (mismo pipeline), pero:

**Ahorros**:
- Lifecycle policies eliminan archivos temp (reduce almacenamiento S3)
- Sin Lambdas intermedias innecesarias (mismos 2 Lambdas que ya existen)

**Costos adicionales**:
- Versionado en S3 (mínimo, solo para archivos importantes)
- CloudWatch Logs con retención (ya existen, solo formalizados)

**Estimación**: Costos similares, posible ahorro de 5-10% en S3.

## Recomendaciones

### Para Migración Inmediata

1. **Usa Opción 1 (Recreación)** si puedes permitirte downtime de 10-15 minutos
2. Agenda la migración fuera de horario pico
3. Ten backup completo de S3 antes de empezar
4. Prueba el despliegue en cuenta de desarrollo primero (si está disponible)

### Para Migración Sin Downtime

1. **Usa Opción 3 (Híbrida)** con `project_name = "br-videotomd-v2"`
2. Prueba exhaustivamente antes de cambiar el trigger
3. Mantén infraestructura antigua por 1-2 semanas como fallback

### Mejores Prácticas Post-Migración

1. **Nunca modifiques recursos manualmente** - Usa solo Terraform
2. **Versiona el código Terraform** en Git
3. **Usa workspaces o tfvars** para múltiples ambientes
4. **Configura remote backend** para state de Terraform (S3 + DynamoDB)
5. **Implementa CI/CD** para cambios de infraestructura

## Troubleshooting

### Error: "Resource already exists"

Si Terraform intenta crear un recurso que ya existe:

```bash
# Importar el recurso existente
terraform import <resource_address> <resource_id>
```

### Error: "Cannot delete non-empty bucket"

```bash
# Vaciar bucket primero
aws s3 rm s3://br-videotomd --recursive
```

### Error: IAM role policies conflict

Si las políticas IAM no coinciden:

1. Eliminar políticas inline manualmente
2. Dejar que Terraform recree las políticas consolidadas

### State Machine no se puede eliminar

```bash
# Esperar a que terminen ejecuciones en curso
aws stepfunctions list-executions --state-machine-arn <ARN> --status-filter RUNNING

# Si hay ejecuciones bloqueadas, detenerlas
aws stepfunctions stop-execution --execution-arn <EXECUTION_ARN>
```

## Rollback Plan

Si algo sale mal durante la migración:

### Si aún tienes backup

1. Recrear bucket:
   ```bash
   aws s3 mb s3://br-videotomd
   aws s3 sync ./backup-br-videotomd s3://br-videotomd
   ```

2. Recrear roles IAM (desde backup-statemachine.json y otros exports)

3. Recrear Step Function desde definición exportada

### Si Terraform falló a medio camino

1. Revisar qué se creó:
   ```bash
   terraform show
   ```

2. Destruir lo creado:
   ```bash
   terraform destroy
   ```

3. Volver a intentar con cambios corregidos

## Soporte

Para asistencia con la migración:

1. Revisar logs de Terraform: `terraform apply` muestra errores detallados
2. Revisar CloudWatch Logs después de deployment
3. Usar `terraform plan` antes de `apply` para ver cambios
4. Consultar documentación AWS para cada servicio

---

Última actualización: 2026-02-15
