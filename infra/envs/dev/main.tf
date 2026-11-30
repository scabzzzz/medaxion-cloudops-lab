# Root module for dev: wires the modules together. Traffic flow:
#
#   viewer --HTTPS--> CloudFront --HTTP + X-Origin-Verify--> ALB (public subnets)
#          --> target group --> Fargate tasks (private subnets)
#                                   |--> S3 docs bucket (gateway endpoint)
#                                   |--> RDS MySQL (data subnets, TLS)   [optional]
#                                   '--> NAT --> internet (ECR, logs, SSM, Secrets)

data "aws_caller_identity" "current" {}
data "aws_elb_service_account" "current" {}

locals {
  name       = "${var.project}-${var.environment}" # medlab-dev
  account_id = data.aws_caller_identity.current.account_id

  # Account ID suffix keeps globally-unique S3 names collision-free.
  docs_bucket_name     = "${local.name}-docs-${local.account_id}"
  alb_logs_bucket_name = "${local.name}-alb-logs-${local.account_id}"
  alb_logs_prefix      = "alb"

  dataprotection_ssm_prefix = "/${local.name}/dataprotection"
}

# ================================================================ network ===

module "network" {
  source = "../../modules/network"

  name               = local.name
  vpc_cidr           = var.vpc_cidr
  single_nat_gateway = var.single_nat_gateway
}

# ================================================================ S3 ========

module "docs_bucket" {
  source = "../../modules/s3-bucket"

  bucket_name   = local.docs_bucket_name
  force_destroy = true # dev: destroy even with uploads in it
}

# ALB access logs. Two grants because regions differ: older regions (incl.
# us-east-1) deliver as a regional ELB AWS account; newer ones use the
# logdelivery service principal. Granting both is the documented safe default.
data "aws_iam_policy_document" "alb_logs" {
  statement {
    sid       = "ElbAccountDelivery"
    actions   = ["s3:PutObject"]
    resources = ["arn:aws:s3:::${local.alb_logs_bucket_name}/${local.alb_logs_prefix}/AWSLogs/${local.account_id}/*"]
    principals {
      type        = "AWS"
      identifiers = [data.aws_elb_service_account.current.arn]
    }
  }

  statement {
    sid       = "LogDeliveryService"
    actions   = ["s3:PutObject"]
    resources = ["arn:aws:s3:::${local.alb_logs_bucket_name}/${local.alb_logs_prefix}/AWSLogs/${local.account_id}/*"]
    principals {
      type        = "Service"
      identifiers = ["logdelivery.elasticloadbalancing.amazonaws.com"]
    }
  }
}

module "alb_logs_bucket" {
  source = "../../modules/s3-bucket"

  bucket_name                        = local.alb_logs_bucket_name
  force_destroy                      = true
  kms_key_arn                        = null # ALB log delivery only supports SSE-S3
  expiration_days                    = 30
  noncurrent_version_expiration_days = 1
  extra_policy_json                  = data.aws_iam_policy_document.alb_logs.json
}

# ============================================================ ingress =======

# Shared secret between CloudFront and the ALB. Stored in Terraform state,
# which is one reason state lives in an encrypted, private, versioned bucket.
resource "random_password" "origin_verify" {
  length  = 32
  special = false
}

module "alb" {
  source = "../../modules/alb"

  name                       = local.name
  vpc_id                     = module.network.vpc_id
  vpc_cidr                   = module.network.vpc_cidr
  public_subnet_ids          = module.network.public_subnet_ids
  origin_verify_header_value = random_password.origin_verify.result
  access_logs_bucket         = module.alb_logs_bucket.bucket_id
  access_logs_prefix         = local.alb_logs_prefix
  deletion_protection        = false
}

module "cloudfront" {
  source = "../../modules/cloudfront"

  name                       = local.name
  origin_domain_name         = module.alb.alb_dns_name
  origin_verify_header_value = random_password.origin_verify.result
}

# ============================================================ compute =======

module "ecs" {
  source = "../../modules/ecs-service"

  name                  = local.name
  vpc_id                = module.network.vpc_id
  private_subnet_ids    = module.network.private_subnet_ids
  alb_security_group_id = module.alb.security_group_id
  target_group_arn      = module.alb.target_group_arn
  image_tag             = var.image_tag

  docs_bucket_arn           = module.docs_bucket.bucket_arn
  dataprotection_ssm_prefix = local.dataprotection_ssm_prefix

  environment = merge(
    {
      APP_ENV                   = var.environment
      APP_VERSION               = var.image_tag # overwritten by the app pipeline
      AWS_REGION                = var.region
      DOCS_BUCKET               = module.docs_bucket.bucket_id
      DATAPROTECTION_SSM_PREFIX = local.dataprotection_ssm_prefix
    },
    var.enable_database ? {
      DB_HOST = module.db[0].address
      DB_PORT = tostring(module.db[0].port)
      DB_NAME = module.db[0].db_name
    } : {}
  )

  # The RDS-managed secret is JSON; ":username::" picks one key out of it.
  secrets = var.enable_database ? {
    DB_USER     = "${module.db[0].master_user_secret_arn}:username::"
    DB_PASSWORD = "${module.db[0].master_user_secret_arn}:password::"
  } : {}
  secret_arns = var.enable_database ? [module.db[0].master_user_secret_arn] : []
}

# ============================================================ data ==========

module "db" {
  source = "../../modules/rds-mysql"
  count  = var.enable_database ? 1 : 0

  name                  = local.name
  vpc_id                = module.network.vpc_id
  data_subnet_ids       = module.network.data_subnet_ids
  app_security_group_id = module.ecs.app_security_group_id
}
