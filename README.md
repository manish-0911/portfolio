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
| `infra/bootstrap/` | One-time stack, applied by hand: remote state bucket and the CI plan/apply roles |
| `.github/workflows/` | `deploy.yml` syncs `site/` to S3 and invalidates CloudFront; `terraform.yml` plans on PRs and applies on `main` after manual approval |

## Terraform pipeline

```
Pull request → fmt + validate → plan (read-only role) → plan posted as a PR comment
Merge to main → fmt + validate → plan → ⏸ approval in "production" environment → apply (scoped role)
```

- **Two roles, least privilege:** `portfolio-tf-plan` is read-only and scoped to this project's resources. `portfolio-tf-apply` is trusted only from the approval-gated `production` environment and limited to `portfolio-*` S3/Lambda/DynamoDB/Logs/Budgets/IAM, HTTP APIs in one region, and CloudFront distributions + OAC. It has no Route 53 or ACM write access unless a hosted zone is configured.
- **Permissions boundary:** every role the stack creates must carry `portfolio-boundary`, and the apply role can't create or edit a role without it, remove it, or edit the boundary policy. Even a malicious inline policy can't exceed the boundary, which closes the IAM privilege-escalation path.
- **Validated:** all CI and boundary policies pass IAM Access Analyzer `validate-policy` with no findings.
- **The pipeline can't change its own permissions:** both roles live in `infra/bootstrap/`, which only a human applies, and the apply role explicitly denies IAM actions on them.
- **State safety:** S3 backend with native locking; the apply role can't delete or reconfigure the state bucket.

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
