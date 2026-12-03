data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  issuer     = "oidc.circleci.com/org/${var.circleci_org_id}"

  provider_arn = var.create_oidc_provider ? aws_iam_openid_connect_provider.circleci[0].arn : "arn:aws:iam::${local.account_id}:oidc-provider/${local.issuer}"

  # V2 CircleCI tokens put the VCS origin and ref in the subject. Trust is
  # restricted to this project and to one git ref per role.
  sub_prefix = "org/${var.circleci_org_id}/project/${var.circleci_project_id}/user/*/vcs-origin/*/vcs-ref/"

  roles = {
    push = {
      ref = "refs/heads/${var.staging_branch}"
    }
    staging = {
      ref = "refs/heads/${var.staging_branch}"
    }
    prod = {
      ref = "refs/tags/${var.release_tag_pattern}"
    }
  }

  ecr_read_write = [
    "ecr:BatchGetImage",
    "ecr:DescribeImages",
    "ecr:PutImage",
  ]

  ecs_statements = {
    for env in ["staging", "prod"] : env => [
      {
        Sid      = "ECRAuth"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        # Image tagging only (PutImage on an existing manifest). No layer upload.
        Sid      = "ECRTag"
        Effect   = "Allow"
        Action   = local.ecr_read_write
        Resource = var.ecr_repository_arn
      },
      {
        Sid      = "EC2DescribeSGs"
        Effect   = "Allow"
        Action   = "ec2:DescribeSecurityGroups"
        Resource = "*"
      },
      {
        Sid      = "ECSTaskDefs"
        Effect   = "Allow"
        Action   = ["ecs:DescribeTaskDefinition", "ecs:RegisterTaskDefinition"]
        Resource = "*"
      },
      {
        Sid    = "ECSRunTask"
        Effect = "Allow"
        Action = "ecs:RunTask"
        Resource = [
          "arn:aws:ecs:${var.aws_region}:${local.account_id}:task-definition/${var.app_name}-${env}-*:*",
          "arn:aws:ecs:${var.aws_region}:${local.account_id}:cluster/${var.app_name}-${env}",
        ]
      },
      {
        Sid      = "ECSInspect"
        Effect   = "Allow"
        Action   = ["ecs:DescribeTasks", "ecs:DescribeServices"]
        Resource = "*"
      },
      {
        Sid      = "ECSUpdateService"
        Effect   = "Allow"
        Action   = "ecs:UpdateService"
        Resource = "arn:aws:ecs:${var.aws_region}:${local.account_id}:service/${var.app_name}-${env}/*"
      },
      {
        Sid      = "PassECSRoles"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = "arn:aws:iam::${local.account_id}:role/${var.app_name}-${env}-ecs-*"
      },
    ]
  }

  push_statements = [
    {
      Sid      = "ECRAuth"
      Effect   = "Allow"
      Action   = "ecr:GetAuthorizationToken"
      Resource = "*"
    },
    {
      Sid    = "ECRPush"
      Effect = "Allow"
      Action = [
        "ecr:BatchCheckLayerAvailability",
        "ecr:BatchGetImage",
        "ecr:CompleteLayerUpload",
        "ecr:InitiateLayerUpload",
        "ecr:PutImage",
        "ecr:UploadLayerPart",
      ]
      Resource = var.ecr_repository_arn
    },
  ]
}

resource "aws_iam_openid_connect_provider" "circleci" {
  count = var.create_oidc_provider ? 1 : 0

  url             = "https://${local.issuer}"
  client_id_list  = [var.circleci_org_id]
  thumbprint_list = var.oidc_thumbprints
}

data "aws_iam_policy_document" "trust" {
  for_each = local.roles

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.issuer}:aud"
      values   = [var.circleci_org_id]
    }

    condition {
      test     = "StringLike"
      variable = "${local.issuer}:sub"
      values   = ["${local.sub_prefix}${each.value.ref}"]
    }
  }
}

resource "aws_iam_role" "ci" {
  for_each = local.roles

  name               = "${var.app_name}-ci-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.trust[each.key].json
}

resource "aws_iam_role_policy" "push" {
  name = "ecr-push"
  role = aws_iam_role.ci["push"].id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.push_statements
  })
}

resource "aws_iam_role_policy" "ecs" {
  for_each = { for env in ["staging", "prod"] : env => env }

  name = "ecs-${each.key}"
  role = aws_iam_role.ci[each.key].id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.ecs_statements[each.key]
  })
}
