# medaxion-cloudops-lab

A small, production-shaped AWS environment built to learn and demo **GitHub Actions, Terraform, ECS Fargate, ALB, CloudFront and S3**, prepared for a Director of Cloud Operations interview at Medaxion.

The app is a fictional healthcare site ("CareBridge Health (demo)") in **C# / ASP.NET Core 10** on **Alpine**. It uses fake data only, never PHI.

## Architecture

```
Browser ──HTTPS──▶ CloudFront  (*.cloudfront.net cert, Shield Standard, /css/* cached)
                      │  HTTP + secret X-Origin-Verify header
                      ▼
                    ALB  (public subnets; SG = CloudFront prefix list only;
                      │   listener 403s anything without the header)
                      ▼
                    Target group (ip, :8080, /health)
                      ▼
                    ECS Fargate ×2  (private subnets, 2 AZs, no public IP,
                      │              read-only root FS, non-root user)
                      ├──▶ S3 documents bucket   (task role, free gateway endpoint)
                      ├──▶ RDS MySQL 8.4         (optional, data subnets, TLS enforced)
                      └──▶ NAT ──▶ internet      (ECR, CloudWatch Logs, SSM, Secrets Manager)
```

| Path | What |
|---|---|
| `app/` | ASP.NET Core Razor Pages app, xUnit tests, multi-stage Alpine Dockerfile, docker-compose (app + MySQL) |
| `infra/bootstrap/` | One-time setup, local state: Terraform state bucket, GitHub OIDC provider, CI roles |
| `infra/modules/` | `network`, `s3-bucket`, `alb`, `cloudfront`, `ecs-service`, `rds-mysql` |
| `infra/envs/dev/` | Root module that wires the modules together (S3 backend with native locking) |
| `.github/workflows/` | `terraform.yml` (plan → approve → apply), `app.yml` (build → test → deploy), `destroy.yml` |

## Run locally (free)

```bash
cd app
dotnet test --solution HealthPortal.slnx
docker compose up --build -d      # http://localhost:8088
docker compose down -v
```

## Deploy to AWS

CI uses **OIDC only**, with no stored AWS keys. Applies and deploys need approval from a required reviewer on the `dev` GitHub Environment.

1. **Bootstrap** (once, with admin credentials):
   `cd infra/bootstrap && terraform init && terraform apply`
2. **Repo variables:** `AWS_REGION`, `TF_STATE_BUCKET`, `AWS_PLAN_ROLE_ARN`, `AWS_DEPLOY_ROLE_ARN`, all taken from the bootstrap outputs.
3. **Environment `dev`:** add the owner as a required reviewer, and allow deployments from `main` only.
4. **Push to `main`:** `terraform.yml` plans, waits for approval, then applies.
5. **Deploy the app:** `app.yml` builds the image, tags it with the git SHA, pushes it to ECR and rolls it out to ECS. It then smoke-tests through CloudFront and checks that the ALB refuses direct access.

**Chicken-and-egg:** Terraform creates ECR and the ECS service *before* any image exists, so tasks fail to start until the first `app.yml` deploy. That's expected. Approve the Terraform apply first, then the app deploy.

## Cost (us-east-1, rough)

| Item | ~$/day |
|---|---|
| NAT Gateway + EIP | 1.20 |
| ALB + 2 public IPv4 | 0.78 |
| Fargate 2 × (0.25 vCPU, 0.5 GB) | 0.59 |
| CloudFront | free tier |
| RDS db.t4g.micro (`enable_database = true`) | +0.50 |
| **Total** | **~$2.40–2.90/day** |

**Destroy between sessions:** run the `destroy` workflow, or `terraform destroy` in `infra/envs/dev`. The bootstrap stack can stay; it costs pennies.
