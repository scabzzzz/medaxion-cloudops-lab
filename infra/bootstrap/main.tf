# One-time, run locally with admin credentials. Creates everything CI needs to
# run WITHOUT any long-lived AWS keys:
#   1. S3 bucket for Terraform remote state (with native S3 locking)
#   2. GitHub's OIDC identity provider in IAM
#   3. Two roles GitHub Actions can assume via OIDC:
#        medlab-gha-plan   - read-only, for PR plans
#        medlab-gha-deploy - admin, ONLY from the approval-gated "dev" environment

data "aws_caller_identity" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  state_bucket = "medlab-tfstate-${local.account_id}"
  oidc_url     = "token.actions.githubusercontent.com"
  oidc_arn = var.create_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : (
    "arn:aws:iam::${local.account_id}:oidc-provider/${local.oidc_url}"
  )
}

# =========================================================== state bucket ===

resource "aws_s3_bucket" "state" {
  bucket = local.state_bucket

  # Losing state means Terraform "forgets" every resource. Make deleting this
  # bucket a deliberate, two-step act (edit code, then destroy).
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Versioning = undo button for state: every apply's state is recoverable.
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }
  depends_on = [aws_s3_bucket_versioning.state]
}

data "aws_iam_policy_document" "state_tls_only" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "state" {
  bucket     = aws_s3_bucket.state.id
  policy     = data.aws_iam_policy_document.state_tls_only.json
  depends_on = [aws_s3_bucket_public_access_block.state]
}

# ====================================================== GitHub OIDC =========

# Lets IAM trust short-lived JWTs that GitHub mints for each workflow run.
# (AWS validates GitHub's certificate chain itself; thumbprints are no longer
# required.)
resource "aws_iam_openid_connect_provider" "github" {
  count          = var.create_oidc_provider ? 1 : 0
  url            = "https://${local.oidc_url}"
  client_id_list = ["sts.amazonaws.com"]
}

# The "sub" claim says WHERE a workflow runs. Pinning it is the security
# boundary: forks, other repos and other branches can't assume these roles.
#   <prefix>:pull_request          - any PR job in this repo
#   <prefix>:ref:refs/heads/main   - jobs on main (no environment)
#   <prefix>:environment:dev       - jobs that declare `environment: dev`
# where <prefix> = repo:OWNER@OWNER_ID/REPO@REPO_ID (GitHub immutable subject).
data "aws_iam_policy_document" "plan_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [local.oidc_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_url}:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_url}:sub"
      values = [
        "${var.github_oidc_subject_prefix}:pull_request",
        "${var.github_oidc_subject_prefix}:ref:refs/heads/main",
      ]
    }
  }
}

data "aws_iam_policy_document" "deploy_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [local.oidc_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_url}:aud"
      values   = ["sts.amazonaws.com"]
    }
    # Only jobs in the approval-gated environment. A PR author can't edit a
    # workflow to grab admin creds: their job isn't in the "dev" environment
    # until a required reviewer approves it.
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_url}:sub"
      values   = ["${var.github_oidc_subject_prefix}:environment:${var.deploy_environment}"]
    }
  }
}

# ---- plan role: read-only + state read/write (locks are written even on plan)
resource "aws_iam_role" "plan" {
  name                 = "medlab-gha-plan"
  assume_role_policy   = data.aws_iam_policy_document.plan_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "plan_readonly" {
  role       = aws_iam_role.plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "state_access" {
  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }
  statement {
    sid       = "ReadWriteStateAndLock"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/*"]
  }
}

resource "aws_iam_role_policy" "plan_state" {
  name   = "terraform-state"
  role   = aws_iam_role.plan.id
  policy = data.aws_iam_policy_document.state_access.json
}

# ---- deploy role: admin, gated by the GitHub Environment approval.
# Acceptable for a lab. Production: a scoped policy (or permissions boundary)
# limited to the services this stack manages, plus SCPs at the org level.
resource "aws_iam_role" "deploy" {
  name                 = "medlab-gha-deploy"
  assume_role_policy   = data.aws_iam_policy_document.deploy_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "deploy_admin" {
  role       = aws_iam_role.deploy.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
