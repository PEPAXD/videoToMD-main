# ============================================================================
# Outputs - EventBridge Module
# ============================================================================

output "rule_name" {
  description = "Nombre de la regla EventBridge"
  value       = aws_cloudwatch_event_rule.s3_trigger.name
}

output "rule_arn" {
  description = "ARN de la regla EventBridge"
  value       = aws_cloudwatch_event_rule.s3_trigger.arn
}

output "rule_id" {
  description = "ID de la regla EventBridge"
  value       = aws_cloudwatch_event_rule.s3_trigger.id
}
