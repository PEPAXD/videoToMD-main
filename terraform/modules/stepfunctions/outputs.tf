# ============================================================================
# Outputs - Step Functions Module
# ============================================================================

output "state_machine_arn" {
  description = "ARN de la Step Function"
  value       = aws_sfn_state_machine.pipeline.arn
}

output "state_machine_name" {
  description = "Nombre de la Step Function"
  value       = aws_sfn_state_machine.pipeline.name
}

output "state_machine_id" {
  description = "ID de la Step Function"
  value       = aws_sfn_state_machine.pipeline.id
}

output "cloudwatch_log_group_name" {
  description = "Nombre del CloudWatch Log Group"
  value       = aws_cloudwatch_log_group.stepfunctions.name
}
