# ============================================================================
# EventBridge Module - Trigger automático del pipeline
# ============================================================================
# Detecta cuando se sube un video al prefijo "videos/" en S3 y dispara
# la Step Function automáticamente
# ============================================================================

# ----------------------------------------------------------------------------
# EventBridge Rule - Detectar Object Created en S3
# ----------------------------------------------------------------------------

resource "aws_cloudwatch_event_rule" "s3_trigger" {
  name        = "${var.project_name}-s3-trigger"
  description = "Dispara el pipeline cuando se sube un video a S3"

  event_pattern = jsonencode({
    source      = ["aws.s3"]
    detail-type = ["Object Created"]
    detail = {
      bucket = {
        name = [var.bucket_name]
      }
      object = {
        key = [{
          prefix = var.trigger_prefix
        }]
      }
    }
  })

  tags = {
    Name        = "${var.project_name}-s3-trigger"
    Description = "Trigger automático para pipeline de video a markdown"
  }
}

# ----------------------------------------------------------------------------
# EventBridge Target - Invocar Step Function
# ----------------------------------------------------------------------------

resource "aws_cloudwatch_event_target" "stepfunctions" {
  rule     = aws_cloudwatch_event_rule.s3_trigger.name
  arn      = var.state_machine_arn
  role_arn = var.eventbridge_role_arn

  # Transformar el evento de S3 en input para Step Functions
  input_transformer {
    input_paths = {
      bucket = "$.detail.bucket.name"
      key    = "$.detail.object.key"
      id     = "$.id"
    }

    # IMPORTANTE: No usar jsonencode() aquí porque escapa < y >
    # y EventBridge necesita <variable> sin escape para sustituir
    input_template = "{\"videoUri\":\"s3://<bucket>/<key>\",\"jobId\":\"job-<id>\"}"
  }
}
