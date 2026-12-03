# Shared helpers for the ci/ scripts. Sourced, not run directly.
#
# Required environment for every script:
#   APP_NAME         e.g. unicycling-registration. Also the ECS name prefix.
#   AWS_REGION       e.g. us-west-2
#   AWS_ACCOUNT_ID   account that holds the ECR repository
#   ENVIRONMENT      staging or prod
# Optional:
#   ECR_REPOSITORY   defaults to APP_NAME

set -euo pipefail

require_env() {
  local name
  for name in "$@"; do
    if [ -z "${!name:-}" ]; then
      echo "error: ${name} must be set" >&2
      exit 2
    fi
  done
}

case "${ENVIRONMENT:-}" in
  staging|prod) ;;
  *)
    echo "error: ENVIRONMENT must be staging or prod (got '${ENVIRONMENT:-}')" >&2
    exit 2
    ;;
esac

ECR_REPOSITORY="${ECR_REPOSITORY:-${APP_NAME:-}}"

# Full ECR repository URL, without a tag.
ecr_repo_url() {
  echo "${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPOSITORY}"
}

# Cluster and service names follow the ecs-app module: <app>-<env>, <app>-<env>-web, <app>-<env>-sidekiq.
cluster_name() { echo "${APP_NAME}-${ENVIRONMENT}"; }
family_name() { echo "${APP_NAME}-${ENVIRONMENT}-$1"; }
service_name() { echo "${APP_NAME}-${ENVIRONMENT}-$1"; }

# Register a new revision of a family, with the named container's image replaced.
# Prints the new task definition ARN.
# Usage: register_revision <web|sidekiq> <container-name> <image-uri>
register_revision() {
  local kind="$1" container="$2" image="$3" tmpfile
  tmpfile="$(mktemp)"
  aws ecs describe-task-definition \
    --task-definition "$(family_name "$kind")" \
    --query 'taskDefinition' --output json |
    jq --arg name "$container" --arg image "$image" \
      'del(.taskDefinitionArn,.revision,.status,.requiresAttributes,.compatibilities,.registeredAt,.registeredBy) |
       .containerDefinitions |= map(if .name == $name then .image = $image else . end)' \
      > "$tmpfile"
  aws ecs register-task-definition \
    --cli-input-json "file://${tmpfile}" \
    --query 'taskDefinition.taskDefinitionArn' --output text
  rm -f "$tmpfile"
}

# The awsvpcConfiguration of the web service, so one-off tasks run in the
# same subnets and security groups as the app. Prints JSON.
service_network_config() {
  aws ecs describe-services \
    --cluster "$(cluster_name)" --services "$(service_name web)" \
    --query 'services[0].networkConfiguration.awsvpcConfiguration' --output json
}
