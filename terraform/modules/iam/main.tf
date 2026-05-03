# ============================================================================
# IAM Module - Roles y políticas para br-videoToMD
# ============================================================================

# ----------------------------------------------------------------------------
# Lambda Execution Role
# ----------------------------------------------------------------------------

resource "aws_iam_role" "lambda" {
  name               = "${var.project_name}-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json

  description = "Rol de ejecución para las funciones Lambda del pipeline br-videoToMD"
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

# Política AWS gestionada para logs básicos
resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Política inline para acceso a S3, Transcribe, Bedrock y MediaConvert
resource "aws_iam_role_policy" "lambda_permissions" {
  name   = "LambdaPermissions"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda_permissions.json
}

data "aws_iam_policy_document" "lambda_permissions" {
  # Acceso a S3
  statement {
    sid    = "S3Access"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:ListBucket"
    ]
    resources = [
      "arn:aws:s3:::${var.bucket_name}",
      "arn:aws:s3:::${var.bucket_name}/*"
    ]
  }

  # Acceso a Transcribe
  statement {
    sid    = "TranscribeAccess"
    effect = "Allow"
    actions = [
      "transcribe:StartTranscriptionJob",
      "transcribe:GetTranscriptionJob"
    ]
    resources = ["*"]
  }

  # Acceso a Bedrock
  statement {
    sid    = "BedrockAccess"
    effect = "Allow"
    actions = [
      "bedrock:InvokeModel"
    ]
    resources = [
      "arn:aws:bedrock:*::foundation-model/anthropic.claude-*",
      "arn:aws:bedrock:${var.aws_region}:${var.aws_account_id}:inference-profile/us.anthropic.claude-*"
    ]
  }

  # Acceso a MediaConvert
  statement {
    sid    = "MediaConvertAccess"
    effect = "Allow"
    actions = [
      "mediaconvert:CreateJob",
      "mediaconvert:GetJob",
      "mediaconvert:DescribeEndpoints"
    ]
    resources = ["*"]
  }

  # PassRole para MediaConvert
  statement {
    sid    = "PassRoleToMediaConvert"
    effect = "Allow"
    actions = [
      "iam:PassRole"
    ]
    resources = [aws_iam_role.mediaconvert.arn]
  }
}

# ----------------------------------------------------------------------------
# Step Functions Execution Role
# ----------------------------------------------------------------------------

resource "aws_iam_role" "stepfunctions" {
  name               = "${var.project_name}-sfn-role"
  assume_role_policy = data.aws_iam_policy_document.sfn_assume.json

  description = "Rol de ejecución para la Step Function del pipeline br-videoToMD"
}

data "aws_iam_policy_document" "sfn_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "stepfunctions_permissions" {
  name   = "${var.project_name}-sfn-permissions"
  role   = aws_iam_role.stepfunctions.id
  policy = data.aws_iam_policy_document.sfn_permissions.json
}

data "aws_iam_policy_document" "sfn_permissions" {
  # Invocar funciones Lambda
  statement {
    sid    = "InvokeLambda"
    effect = "Allow"
    actions = [
      "lambda:InvokeFunction"
    ]
    resources = var.lambda_function_arns
  }

  # Invocar modelos de Bedrock
  statement {
    sid    = "BedrockInvoke"
    effect = "Allow"
    actions = [
      "bedrock:InvokeModel"
    ]
    resources = [
      "arn:aws:bedrock:*::foundation-model/anthropic.claude-*",
      "arn:aws:bedrock:${var.aws_region}:${var.aws_account_id}:inference-profile/us.anthropic.claude-*"
    ]
  }

  # Acceso a MediaConvert (integración directa AWS SDK)
  statement {
    sid    = "MediaConvertSync"
    effect = "Allow"
    actions = [
      "mediaconvert:CreateJob",
      "mediaconvert:GetJob",
      "mediaconvert:DescribeEndpoints"
    ]
    resources = ["*"]
  }

  # Acceso a Transcribe (integración directa AWS SDK)
  statement {
    sid    = "TranscribeSync"
    effect = "Allow"
    actions = [
      "transcribe:StartTranscriptionJob",
      "transcribe:GetTranscriptionJob"
    ]
    resources = ["*"]
  }

  # Acceso a S3
  statement {
    sid    = "S3AccessUnified"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:ListBucket"
    ]
    resources = [
      "arn:aws:s3:::${var.bucket_name}",
      "arn:aws:s3:::${var.bucket_name}/*"
    ]
  }

  # PassRole para MediaConvert
  statement {
    sid    = "PassRoleToMediaConvert"
    effect = "Allow"
    actions = [
      "iam:PassRole"
    ]
    resources = [aws_iam_role.mediaconvert.arn]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["mediaconvert.amazonaws.com"]
    }
  }

  # EventBridge para integración síncrona con MediaConvert
  statement {
    sid    = "EventBridgeForSyncIntegration"
    effect = "Allow"
    actions = [
      "events:PutTargets",
      "events:PutRule",
      "events:DescribeRule"
    ]
    resources = [
      "arn:aws:events:${var.aws_region}:${var.aws_account_id}:rule/StepFunctionsGetEventsForMediaConvertJobsRule"
    ]
  }
}

# ----------------------------------------------------------------------------
# MediaConvert Service Role
# ----------------------------------------------------------------------------

resource "aws_iam_role" "mediaconvert" {
  name               = "${var.project_name}-mediaconvert-role"
  assume_role_policy = data.aws_iam_policy_document.mediaconvert_assume.json

  description = "Rol para AWS MediaConvert para extraer audio de videos"
}

data "aws_iam_policy_document" "mediaconvert_assume" {
  statement {
    sid     = "MediaConvertAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["mediaconvert.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "mediaconvert_s3_access" {
  name   = "MediaConvertS3Access"
  role   = aws_iam_role.mediaconvert.id
  policy = data.aws_iam_policy_document.mediaconvert_s3_access.json
}

data "aws_iam_policy_document" "mediaconvert_s3_access" {
  statement {
    sid    = "S3ReadWrite"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject"
    ]
    resources = [
      "arn:aws:s3:::${var.bucket_name}/*"
    ]
  }
}

# ----------------------------------------------------------------------------
# EventBridge Execution Role
# ----------------------------------------------------------------------------

resource "aws_iam_role" "eventbridge" {
  name               = "${var.project_name}-eventbridge-role"
  assume_role_policy = data.aws_iam_policy_document.eventbridge_assume.json

  description = "Rol para EventBridge para invocar Step Functions desde eventos S3"
}

data "aws_iam_policy_document" "eventbridge_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "eventbridge_start_sfn" {
  name   = "start-sfn"
  role   = aws_iam_role.eventbridge.id
  policy = data.aws_iam_policy_document.eventbridge_start_sfn.json
}

data "aws_iam_policy_document" "eventbridge_start_sfn" {
  statement {
    sid    = "StartStepFunctions"
    effect = "Allow"
    actions = [
      "states:StartExecution"
    ]
    resources = [var.state_machine_arn]
  }
}
