# ============================================================================
# Step Functions Module - State Machine de orquestación
# ============================================================================
# Pipeline completo:
# 1. StartMediaConvert -> Convierte video a audio MP3
# 2. WaitMediaConvert -> Polling hasta que complete
# 3. StartTranscribe -> Transcribe audio con speaker diarization
# 4. WaitTranscribe -> Polling hasta que complete
# 5. PreparePrompt -> Lambda lee transcripción y prepara prompt
# 6. InvokeBedrock -> Bedrock (Claude) genera markdown estructurado
# 7. GenerateMarkdown -> Lambda guarda resultado en S3
# ============================================================================

locals {
  # Definición de la state machine en JSON
  state_machine_definition = jsonencode({
    Comment = "br-videoToMD Pipeline - Video to Markdown via MediaConvert + Transcribe + Bedrock"
    StartAt = "StartMediaConvert"
    States = {
      # ======================================================================
      # MediaConvert: Extraer audio del video
      # ======================================================================
      StartMediaConvert = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:mediaconvert:createJob"
        Parameters = {
          Role = var.mediaconvert_role_arn
          Settings = {
            Inputs = [{
              "FileInput.$" = "$.videoUri"
              AudioSelectors = {
                "Audio Selector 1" = {
                  DefaultSelection = "DEFAULT"
                }
              }
            }]
            OutputGroups = [{
              Name = "Audio Output"
              OutputGroupSettings = {
                Type = "FILE_GROUP_SETTINGS"
                FileGroupSettings = {
                  "Destination.$" = "States.Format('s3://${var.bucket_name}/temp/audio/{}/', $.jobId)"
                }
              }
              Outputs = [{
                NameModifier = "audio"
                AudioDescriptions = [{
                  CodecSettings = {
                    Codec = "MP3"
                    Mp3Settings = {
                      Bitrate         = 128000
                      Channels        = 2
                      RateControlMode = "CBR"
                      SampleRate      = 44100
                    }
                  }
                }]
                ContainerSettings = {
                  Container = "RAW"
                }
              }]
            }]
          }
        }
        ResultSelector = {
          "mediaConvertJobId.$" = "$.Job.Id"
          "audioUri.$"          = "States.Format('s3://${var.bucket_name}/temp/audio/{}/audio.mp3', $.Job.Id)"
        }
        ResultPath = "$.mediaConvert"
        Next       = "WaitMediaConvert"
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "HandleError"
          ResultPath  = "$.error"
        }]
      }

      WaitMediaConvert = {
        Type    = "Wait"
        Seconds = 30
        Next    = "CheckMediaConvert"
      }

      CheckMediaConvert = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:mediaconvert:getJob"
        Parameters = {
          "Id.$" = "$.mediaConvert.mediaConvertJobId"
        }
        ResultSelector = {
          "status.$" = "$.Job.Status"
        }
        ResultPath = "$.mediaConvertStatus"
        Next       = "IsMediaConvertDone"
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "HandleError"
          ResultPath  = "$.error"
        }]
      }

      IsMediaConvertDone = {
        Type = "Choice"
        Choices = [
          {
            Variable     = "$.mediaConvertStatus.status"
            StringEquals = "COMPLETE"
            Next         = "GetAudioUri"
          },
          {
            Variable     = "$.mediaConvertStatus.status"
            StringEquals = "ERROR"
            Next         = "HandleError"
          }
        ]
        Default = "WaitMediaConvert"
      }

      GetAudioUri = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:s3:listObjectsV2"
        Parameters = {
          Bucket     = var.bucket_name
          "Prefix.$" = "States.Format('temp/audio/{}', $.jobId)"
          MaxKeys    = 1
        }
        ResultSelector = {
          "audioUri.$" = "States.Format('s3://${var.bucket_name}/{}', $.Contents[0].Key)"
        }
        ResultPath = "$.audioOutput"
        Next       = "StartTranscribe"
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "HandleError"
          ResultPath  = "$.error"
        }]
      }

      # ======================================================================
      # Amazon Transcribe: Transcribir audio a texto
      # ======================================================================
      StartTranscribe = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:transcribe:startTranscriptionJob"
        Parameters = {
          "TranscriptionJobName.$" = "States.Format('${var.project_name}-{}', $.jobId)"
          LanguageCode             = var.transcribe_language
          Media = {
            "MediaFileUri.$" = "$.audioOutput.audioUri"
          }
          OutputBucketName = var.bucket_name
          "OutputKey.$"    = "States.Format('temp/transcribe/{}/transcript.json', $.jobId)"
          Settings = {
            ShowSpeakerLabels = true
            MaxSpeakerLabels  = var.max_speakers
          }
        }
        ResultSelector = {
          "transcribeJobName.$" = "$.TranscriptionJob.TranscriptionJobName"
        }
        ResultPath = "$.transcribe"
        Next       = "WaitTranscribe"
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "HandleError"
          ResultPath  = "$.error"
        }]
      }

      WaitTranscribe = {
        Type    = "Wait"
        Seconds = 60
        Next    = "CheckTranscribe"
      }

      CheckTranscribe = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:transcribe:getTranscriptionJob"
        Parameters = {
          "TranscriptionJobName.$" = "$.transcribe.transcribeJobName"
        }
        ResultSelector = {
          "status.$" = "$.TranscriptionJob.TranscriptionJobStatus"
        }
        ResultPath = "$.transcribeStatus"
        Next       = "IsTranscribeDone"
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "HandleError"
          ResultPath  = "$.error"
        }]
      }

      IsTranscribeDone = {
        Type = "Choice"
        Choices = [
          {
            Variable     = "$.transcribeStatus.status"
            StringEquals = "COMPLETED"
            Next         = "GetTranscriptUri"
          },
          {
            Variable     = "$.transcribeStatus.status"
            StringEquals = "FAILED"
            Next         = "HandleError"
          }
        ]
        Default = "WaitTranscribe"
      }

      GetTranscriptUri = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:transcribe:getTranscriptionJob"
        Parameters = {
          "TranscriptionJobName.$" = "$.transcribe.transcribeJobName"
        }
        ResultSelector = {
          "transcriptUri.$" = "$.TranscriptionJob.Transcript.TranscriptFileUri"
        }
        ResultPath = "$.transcribeStatus"
        Next       = "PreparePrompt"
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "HandleError"
          ResultPath  = "$.error"
        }]
      }

      # ======================================================================
      # Lambda: Preparar prompt para Bedrock
      # ======================================================================
      PreparePrompt = {
        Type       = "Task"
        Resource   = var.lambda_prepare_arn
        ResultPath = "$.promptData"
        Next       = "InvokeBedrock"
        Retry = [{
          ErrorEquals     = ["Lambda.ServiceException"]
          IntervalSeconds = 5
          MaxAttempts     = 2
          BackoffRate     = 2
        }]
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "HandleError"
          ResultPath  = "$.error"
        }]
      }

      # ======================================================================
      # Bedrock: Generar markdown estructurado con Claude
      # ======================================================================
      InvokeBedrock = {
        Type     = "Task"
        Resource = "arn:aws:states:::bedrock:invokeModel"
        Parameters = {
          ModelId = var.bedrock_model_id
          Body = {
            anthropic_version = "bedrock-2023-05-31"
            max_tokens        = 32768
            messages = [{
              role        = "user"
              "content.$" = "$.promptData.prompt"
            }]
          }
        }
        ResultSelector = {
          "markdown.$" = "$.Body.content[0].text"
        }
        ResultPath = "$.bedrockResponse"
        Next       = "GenerateMarkdown"
        Retry = [{
          ErrorEquals = [
            "Bedrock.ThrottlingException",
            "Bedrock.ServiceUnavailableException"
          ]
          IntervalSeconds = 15
          MaxAttempts     = 3
          BackoffRate     = 2
        }]
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "HandleError"
          ResultPath  = "$.error"
        }]
      }

      # ======================================================================
      # Lambda: Guardar markdown en S3
      # ======================================================================
      GenerateMarkdown = {
        Type     = "Task"
        Resource = var.lambda_generate_arn
        Parameters = {
          "markdown.$"     = "$.bedrockResponse.markdown"
          "original_key.$" = "$.videoUri"
          "job_name.$"     = "$.jobId"
        }
        End = true
        Retry = [{
          ErrorEquals     = ["Lambda.ServiceException"]
          IntervalSeconds = 5
          MaxAttempts     = 3
          BackoffRate     = 2
        }]
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "HandleError"
          ResultPath  = "$.error"
        }]
      }

      # ======================================================================
      # Error Handler
      # ======================================================================
      HandleError = {
        Type  = "Fail"
        Error = "PipelineError"
        Cause = "Pipeline execution failed - check execution history for details"
      }
    }
  })
}

# ----------------------------------------------------------------------------
# Step Functions State Machine
# ----------------------------------------------------------------------------

resource "aws_sfn_state_machine" "pipeline" {
  name     = "${var.project_name}-pipeline"
  role_arn = var.sfn_role_arn

  definition = local.state_machine_definition

  # Logging desactivado - activar requiere permisos adicionales en IAM role
  logging_configuration {
    include_execution_data = false
    level                  = "OFF"
  }

  tags = {
    Name        = "${var.project_name}-pipeline"
    Description = "Pipeline de conversión de video a markdown"
  }
}

# ----------------------------------------------------------------------------
# CloudWatch Log Group para Step Functions
# ----------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "stepfunctions" {
  name              = "/aws/stepfunctions/${var.project_name}-pipeline"
  retention_in_days = 7

  tags = {
    Name = "${var.project_name}-sfn-logs"
  }
}
