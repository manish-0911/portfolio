# Portfolio: serverless on AWS, built with Terraform

Personal portfolio site, hosted on infrastructure I define as code.

```
GitHub push → GitHub Actions (OIDC) → S3 (private) ← CloudFront (OAC, HTTPS) ← Users
                                                   └─ /api/* → API Gateway → Lambda → DynamoDB (visitor counter)
```

| Folder | What's in it |
|---|---|
| `site/` | The static site (HTML, CSS, JS, no build step) |
| `infra/` | Terraform: S3, CloudFront + OAC, API Gateway, Lambda, DynamoDB, GitHub OIDC role, AWS Budgets, optional ACM + Route 53 |
| `.github/workflows/` | `deploy.yml` syncs `site/` to S3 and invalidates CloudFront; `terraform-ci.yml` runs `fmt` and `validate` |

**Security:** private bucket reachable only through CloudFront Origin Access Control, TLS enforced, AWS managed security headers, least-privilege IAM, no long-lived AWS keys in GitHub (OIDC, scoped to `main`), throttled API.

**Cost:** about $0/month on the AWS free tiers, plus $0.50/month if you use a Route 53 custom domain. A budget alert emails you if spend heads past $2.

## Preview locally

```bash
cd site && python3 -m http.server 8000   # open http://localhost:8000
```

## First-time setup

Requires the AWS CLI configured with an admin profile, and Terraform 1.6 or later.

```bash
cd infra
cp terraform.tfvars.example terraform.tfvars   # set budget_alert_email, optionally a domain
terraform init
terraform plan
terraform apply
terraform output
```

Then in GitHub, go to **Settings → Secrets and variables → Actions → Variables** and add these from the `terraform output` values:

| Variable | From output |
|---|---|
| `AWS_ROLE_ARN` | `github_deploy_role_arn` |
| `AWS_REGION` | `aws_region` |
| `S3_BUCKET` | `s3_bucket` |
| `CLOUDFRONT_DISTRIBUTION_ID` | `cloudfront_distribution_id` |

Run the **Deploy site** workflow (Actions tab → Run workflow), or push a change under `site/`. After that, every push to `main` that touches `site/` deploys automatically.

## Tear down

```bash
cd infra && terraform destroy
```
