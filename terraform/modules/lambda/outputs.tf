# ============================================================================
# Outputs - Lambda Module
# ============================================================================

output "prepare_prompt_arn" {
  description = "ARN de la función Lambda prepare-prompt"
  value       = aws_lambda_function.prepare_prompt.arn
}

output "prepare_prompt_name" {
  description = "Nombre de la función Lambda prepare-prompt"
  value       = aws_lambda_function.prepare_prompt.function_name
}

output "generate_markdown_arn" {
  description = "ARN de la función Lambda generate-markdown"
  value       = aws_lambda_function.generate_markdown.arn
}

output "generate_markdown_name" {
  description = "Nombre de la función Lambda generate-markdown"
  value       = aws_lambda_function.generate_markdown.function_name
}

output "function_arns" {
  description = "Lista de ARNs de todas las funciones Lambda"
  value = [
    aws_lambda_function.prepare_prompt.arn,
    aws_lambda_function.generate_markdown.arn
  ]
}

output "function_names" {
  description = "Lista de nombres de todas las funciones Lambda"
  value = [
    aws_lambda_function.prepare_prompt.function_name,
    aws_lambda_function.generate_markdown.function_name
  ]
}
