variable "app_name" {
  description = "Application name, e.g. unicycling-registration. Used in role names and to scope ECS resources to <app_name>-<env>-*."
  type        = string
}

variable "aws_region" {
  description = "Region of the ECS clusters and ECR repository."
  type        = string
}

variable "ecr_repository_arn" {
  description = "ARN of the app's ECR repository."
  type        = string
}

variable "circleci_org_id" {
  description = "CircleCI organization ID (the UUID in the OIDC issuer). Set as the OIDC audience."
  type        = string
}

variable "circleci_project_id" {
  description = "CircleCI project ID of the app. Only this project can assume the roles."
  type        = string
}

variable "create_oidc_provider" {
  description = "Create the account-wide IAM OIDC provider for CircleCI. Set false in every app after the first one in the same AWS account."
  type        = bool
  default     = true
}

variable "oidc_thumbprints" {
  description = "Thumbprints for the CircleCI OIDC provider. Only used when create_oidc_provider is true. Verify the value before first apply."
  type        = list(string)
  default     = []
}

variable "staging_branch" {
  description = "Git branch whose builds may assume the push and staging roles."
  type        = string
  default     = "main"
}

variable "release_tag_pattern" {
  description = "Git tag pattern whose builds may assume the prod role."
  type        = string
  default     = "v*"
}
