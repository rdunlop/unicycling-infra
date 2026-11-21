output "oidc_provider_arn" {
  description = "ARN of the CircleCI OIDC provider in this account."
  value       = local.provider_arn
}

output "push_role_arn" {
  description = "Role for pushing images to ECR. Assumable from the staging branch only."
  value       = aws_iam_role.ci["push"].arn
}

output "staging_role_arn" {
  description = "Role for deploying to staging. Assumable from the staging branch only."
  value       = aws_iam_role.ci["staging"].arn
}

output "prod_role_arn" {
  description = "Role for deploying to prod. Assumable from release tags only. Cannot upload image layers."
  value       = aws_iam_role.ci["prod"].arn
}
