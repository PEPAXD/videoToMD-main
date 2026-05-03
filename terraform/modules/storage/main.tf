# ============================================================================
# Storage Module - S3 Bucket para br-videoToMD
# ============================================================================
# Bucket unificado con estructura de carpetas:
# - videos/             -> Videos de entrada (trigger del pipeline)
# - temp/audio/         -> Audio extraído por MediaConvert
# - temp/transcribe/    -> Transcripciones JSON de Transcribe
# - output/             -> Markdown final generado
# ============================================================================

resource "aws_s3_bucket" "main" {
  bucket = var.project_name

  tags = {
    Name        = "${var.project_name}-bucket"
    Description = "Bucket principal para pipeline de conversión video a markdown"
  }
}

# ----------------------------------------------------------------------------
# Versionado (opcional pero recomendado)
# ----------------------------------------------------------------------------

resource "aws_s3_bucket_versioning" "main" {
  bucket = aws_s3_bucket.main.id

  versioning_configuration {
    status = "Enabled"
  }
}

# ----------------------------------------------------------------------------
# Encriptación en reposo
# ----------------------------------------------------------------------------

resource "aws_s3_bucket_server_side_encryption_configuration" "main" {
  bucket = aws_s3_bucket.main.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

# ----------------------------------------------------------------------------
# Block Public Access (seguridad)
# ----------------------------------------------------------------------------

resource "aws_s3_bucket_public_access_block" "main" {
  bucket = aws_s3_bucket.main.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ----------------------------------------------------------------------------
# EventBridge Notifications
# ----------------------------------------------------------------------------
# Habilita notificaciones vía EventBridge para objetos creados

resource "aws_s3_bucket_notification" "eventbridge" {
  bucket      = aws_s3_bucket.main.id
  eventbridge = true
}

# ----------------------------------------------------------------------------
# Lifecycle Rules para archivos temporales
# ----------------------------------------------------------------------------
# Elimina archivos temporales después de 7 días

resource "aws_s3_bucket_lifecycle_configuration" "main" {
  bucket = aws_s3_bucket.main.id

  rule {
    id     = "cleanup-temp-files"
    status = "Enabled"

    filter {
      prefix = "temp/"
    }

    expiration {
      days = 7
    }

    noncurrent_version_expiration {
      noncurrent_days = 1
    }
  }

  rule {
    id     = "cleanup-incomplete-uploads"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}
