# CI/CD Pipeline Documentation

## Required GitHub Secrets

| Secret | Description |
|--------|-------------|
| AWS_ACCESS_KEY_ID | AWS access key |
| AWS_SECRET_ACCESS_KEY | AWS secret key |
| ACM_CERTIFICATE_ARN | ACM certificate ARN |

## Workflows

### CI (ci.yaml)
- Triggers: Push to main/develop, PRs
- Actions: Lint, Build, Security scan

### CD (deploy.yaml)
- Triggers: Push to main, Manual
- Actions: Build, Push to ECR, Deploy to EKS

## Manual Deployment

```bash
gh workflow run deploy.yaml -f environment=dev
```
