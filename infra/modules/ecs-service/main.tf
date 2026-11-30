data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

locals {
  service_name = "${var.name}-web"
  account_id   = data.aws_caller_identity.current.account_id
  region       = data.aws_region.current.region
}

# ===================================================================== ECR ===

resource "aws_ecr_repository" "web" {
  name = "${var.name}/web"

  # Immutable tags: ":<git sha>" always means exactly one image. No one can
  # silently overwrite what's running in prod, and rollbacks are trustworthy.
  image_tag_mutability = "IMMUTABLE"

  # dev only: let `terraform destroy` delete the repo even with images in it.
  force_delete = true

  image_scanning_configuration {
    scan_on_push = true # basic CVE scan of OS packages, free
  }
}

resource "aws_ecr_lifecycle_policy" "web" {
  repository = aws_ecr_repository.web.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the last 20 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 20
      }
      action = { type = "expire" }
    }]
  })
}

# ================================================================= cluster ===

resource "aws_ecs_cluster" "this" {
  name = var.name

  setting {
    name  = "containerInsights"
    value = var.container_insights
  }
}

resource "aws_ecs_cluster_capacity_providers" "this" {
  cluster_name       = aws_ecs_cluster.this.name
  capacity_providers = ["FARGATE"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}

resource "aws_cloudwatch_log_group" "web" {
  name              = "/ecs/${local.service_name}"
  retention_in_days = var.log_retention_days
}

# =================================================================== IAM =====
# Two roles, two audiences:
#   execution role - used by the ECS *agent* before the app starts: pull the
#                    image, create log streams, resolve secrets.
#   task role      - used by the *application code* at runtime (AWS SDK).

data "aws_iam_policy_document" "ecs_tasks_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
    # Confused-deputy protection: only tasks in *this* account can assume it.
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "${local.service_name}-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

data "aws_iam_policy_document" "execution_secrets" {
  count = length(var.secret_arns) > 0 ? 1 : 0
  statement {
    sid       = "ReadAppSecrets"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = var.secret_arns
  }
}

resource "aws_iam_role_policy" "execution_secrets" {
  count  = length(var.secret_arns) > 0 ? 1 : 0
  name   = "read-secrets"
  role   = aws_iam_role.execution.id
  policy = data.aws_iam_policy_document.execution_secrets[0].json
}

resource "aws_iam_role" "task" {
  name               = "${local.service_name}-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

data "aws_iam_policy_document" "task" {
  statement {
    sid       = "ListDocsBucket"
    actions   = ["s3:ListBucket"]
    resources = [var.docs_bucket_arn]
    # Least privilege: the app may only list keys under intake/.
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["intake/", "intake/*"]
    }
  }

  statement {
    sid       = "ReadWriteDocs"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${var.docs_bucket_arn}/intake/*"]
  }

  # Shared Data Protection key ring (see Program.cs for why).
  statement {
    sid     = "DataProtectionKeys"
    actions = ["ssm:GetParametersByPath", "ssm:PutParameter"]
    resources = [
      "arn:aws:ssm:${local.region}:${local.account_id}:parameter${var.dataprotection_ssm_prefix}",
      "arn:aws:ssm:${local.region}:${local.account_id}:parameter${var.dataprotection_ssm_prefix}/*",
    ]
  }

  # ECS Exec (`aws ecs execute-command`) tunnels through SSM Session Manager.
  statement {
    sid = "EcsExec"
    actions = [
      "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel",
      "ssmmessages:OpenDataChannel",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "task" {
  name   = "app"
  role   = aws_iam_role.task.id
  policy = data.aws_iam_policy_document.task.json
}

# ===================================================== security group =========

resource "aws_security_group" "app" {
  name        = local.service_name
  description = "ECS tasks: app port from the ALB only"
  vpc_id      = var.vpc_id
  tags        = { Name = local.service_name }
}

resource "aws_vpc_security_group_ingress_rule" "from_alb" {
  security_group_id            = aws_security_group.app.id
  description                  = "App port from ALB"
  ip_protocol                  = "tcp"
  from_port                    = var.container_port
  to_port                      = var.container_port
  referenced_security_group_id = var.alb_security_group_id
}

# Outbound: ECR, CloudWatch Logs, S3, SSM, Secrets Manager (via NAT) and RDS.
# Tightening this means VPC interface endpoints (~$7/mo each per AZ) and
# per-destination rules - a cost/security trade-off worth discussing.
resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.app.id
  description       = "All outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ======================================================= task definition =====

resource "aws_ecs_task_definition" "web" {
  family                   = local.service_name
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  # Writable scratch space, since the root filesystem is read-only.
  volume {
    name = "tmp"
  }

  container_definitions = jsonencode([{
    name      = var.container_name
    image     = "${aws_ecr_repository.web.repository_url}:${var.image_tag}"
    essential = true

    portMappings = [{
      containerPort = var.container_port
      protocol      = "tcp"
    }]

    # Sorted for a stable plan diff.
    environment = [for k in sort(keys(var.environment)) : { name = k, value = var.environment[k] }]
    secrets     = [for k in sort(keys(var.secrets)) : { name = k, valueFrom = var.secrets[k] }]

    # Hardening: an attacker who gets code execution can't modify binaries.
    readonlyRootFilesystem = true
    mountPoints = [{
      sourceVolume  = "tmp"
      containerPath = "/tmp"
      readOnly      = false
    }]

    # Tiny init (PID 1) that reaps zombies and forwards signals, so SIGTERM
    # reaches .NET and the app shuts down gracefully. Also needed by ECS Exec.
    linuxParameters = {
      initProcessEnabled = true
    }

    # Container-level liveness check (separate from the ALB's). busybox wget
    # ships in Alpine; no need to install curl.
    healthCheck = {
      command     = ["CMD-SHELL", "wget -qO- http://localhost:${var.container_port}/health || exit 1"]
      interval    = 15
      timeout     = 5
      retries     = 3
      startPeriod = 20
    }

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.web.name
        awslogs-region        = local.region
        awslogs-stream-prefix = var.container_name
      }
    }
  }])
}

# ================================================================ service =====

resource "aws_ecs_service" "web" {
  name            = local.service_name
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.web.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  enable_execute_command = true
  propagate_tags         = "SERVICE"

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = var.target_group_arn
    container_name   = var.container_name
    container_port   = var.container_port
  }

  # Rolling deploy: start new tasks before stopping old ones (100%/200%), so
  # capacity never drops. If new tasks keep failing health checks, the circuit
  # breaker stops the deploy and rolls back to the last working revision.
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  health_check_grace_period_seconds = var.health_check_grace_period_seconds

  # Split ownership:
  #   task_definition - the app pipeline registers new revisions (new image);
  #                     Terraform must not roll them back on the next apply.
  #   desired_count   - autoscaling changes it; Terraform must not reset it.
  lifecycle {
    ignore_changes = [task_definition, desired_count]
  }

  depends_on = [aws_iam_role_policy.task]
}

# ============================================================ autoscaling ====

resource "aws_appautoscaling_target" "web" {
  service_namespace  = "ecs"
  resource_id        = "service/${aws_ecs_cluster.this.name}/${aws_ecs_service.web.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  min_capacity       = var.min_count
  max_capacity       = var.max_count
}

resource "aws_appautoscaling_policy" "cpu" {
  name               = "${local.service_name}-cpu"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.web.service_namespace
  resource_id        = aws_appautoscaling_target.web.resource_id
  scalable_dimension = aws_appautoscaling_target.web.scalable_dimension

  target_tracking_scaling_policy_configuration {
    target_value = var.cpu_target_percent
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
    scale_out_cooldown = 60
    scale_in_cooldown  = 300 # scale in slowly to avoid flapping
  }
}
