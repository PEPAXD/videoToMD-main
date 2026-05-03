# ============================================================================
# Outputs - IAM Module
# ============================================================================

output "lambda_role_arn" {
  description = "ARN del rol IAM para funciones Lambda"
  value       = aws_iam_role.lambda.arn
}

output "lambda_role_name" {
  description = "Nombre del rol IAM para funciones Lambda"
  value       = aws_iam_role.lambda.name
}

output "sfn_role_arn" {
  description = "ARN del rol IAM para Step Functions"
  value       = aws_iam_role.stepfunctions.arn
}

output "sfn_role_name" {
  description = "Nombre del rol IAM para Step Functions"
  value       = aws_iam_role.stepfunctions.name
}

output "mediaconvert_role_arn" {
  description = "ARN del rol IAM para MediaConvert"
  value       = aws_iam_role.mediaconvert.arn
}

output "mediaconvert_role_name" {
  description = "Nombre del rol IAM para MediaConvert"
  value       = aws_iam_role.mediaconvert.name
}

output "eventbridge_role_arn" {
  description = "ARN del rol IAM para EventBridge"
  value       = aws_iam_role.eventbridge.arn
}

output "eventbridge_role_name" {
  description = "Nombre del rol IAM para EventBridge"
  value       = aws_iam_role.eventbridge.name
}
