# Prompt 19: Create CI/CD Pipeline

## Context

Cost analysis is complete. Now we create the CI/CD pipeline for automated deployments.

**Previous Work:** Cost analysis (Prompt 18)

## Objectives

1. Create GitHub Actions CI workflow
2. Create CD workflow for deployment
3. Document pipeline usage
4. Set up required secrets

## Actions

### Step 1: Create CI Workflow

Create `ci-cd/.github/workflows/ci.yaml`:

```yaml
name: CI - Build and Test

on:
  push:
    branches: [main, develop]
    paths:
      - 'docker/**'
      - 'helm/**'
  pull_request:
    branches: [main]

env:
  AWS_REGION: us-east-1

jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Lint Dockerfiles
        uses: hadolint/hadolint-action@v3.1.0
        with:
          dockerfile: docker/llm-server/Dockerfile

      - name: Lint Helm Chart
        run: |
          helm lint helm/llm-api

  build:
    runs-on: ubuntu-latest
    needs: lint
    steps:
      - uses: actions/checkout@v4

      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@v3

      - name: Build API Gateway
        uses: docker/build-push-action@v5
        with:
          context: docker/api-gateway
          push: false
          tags: llm-eks/api-gateway:${{ github.sha }}
          cache-from: type=gha
          cache-to: type=gha,mode=max

      - name: Run Trivy scan
        uses: aquasecurity/trivy-action@master
        with:
          image-ref: llm-eks/api-gateway:${{ github.sha }}
          format: 'table'
          exit-code: '1'
          severity: 'CRITICAL,HIGH'

  helm-test:
    runs-on: ubuntu-latest
    needs: lint
    steps:
      - uses: actions/checkout@v4

      - name: Set up Helm
        uses: azure/setup-helm@v3

      - name: Helm Template Test
        run: |
          helm template llm-api helm/llm-api \
            --set images.llmServer.repository=test \
            --set images.apiGateway.repository=test \
            --set ingress.tls.certificateArn=test
```

### Step 2: Create CD Workflow

Create `ci-cd/.github/workflows/deploy.yaml`:

```yaml
name: CD - Deploy to EKS

on:
  push:
    branches: [main]
    paths:
      - 'docker/**'
      - 'helm/**'
  workflow_dispatch:
    inputs:
      environment:
        description: 'Environment to deploy'
        required: true
        default: 'dev'
        type: choice
        options:
          - dev
          - staging

env:
  AWS_REGION: us-east-1
  EKS_CLUSTER: llm-eks-dev

jobs:
  deploy:
    runs-on: ubuntu-latest
    environment: ${{ github.event.inputs.environment || 'dev' }}

    steps:
      - uses: actions/checkout@v4

      - name: Configure AWS credentials
        uses: aws-actions/configure-aws-credentials@v4
        with:
          aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region: ${{ env.AWS_REGION }}

      - name: Login to ECR
        id: login-ecr
        uses: aws-actions/amazon-ecr-login@v2

      - name: Build and push API Gateway
        env:
          ECR_REGISTRY: ${{ steps.login-ecr.outputs.registry }}
        run: |
          docker build -t $ECR_REGISTRY/llm-eks-dev/api-gateway:${{ github.sha }} docker/api-gateway
          docker push $ECR_REGISTRY/llm-eks-dev/api-gateway:${{ github.sha }}
          docker tag $ECR_REGISTRY/llm-eks-dev/api-gateway:${{ github.sha }} $ECR_REGISTRY/llm-eks-dev/api-gateway:latest
          docker push $ECR_REGISTRY/llm-eks-dev/api-gateway:latest

      - name: Update kubeconfig
        run: |
          aws eks update-kubeconfig --name ${{ env.EKS_CLUSTER }} --region ${{ env.AWS_REGION }}

      - name: Deploy with Helm
        env:
          ECR_REGISTRY: ${{ steps.login-ecr.outputs.registry }}
        run: |
          helm upgrade --install llm-api helm/llm-api \
            --namespace llm-serving \
            --set images.apiGateway.repository=$ECR_REGISTRY/llm-eks-dev/api-gateway \
            --set images.apiGateway.tag=${{ github.sha }} \
            --set images.llmServer.repository=$ECR_REGISTRY/llm-eks-dev/llm-server \
            --set ingress.tls.certificateArn=${{ secrets.ACM_CERTIFICATE_ARN }} \
            --wait --timeout 10m

      - name: Verify deployment
        run: |
          kubectl rollout status deployment/api-gateway -n llm-serving
          kubectl get pods -n llm-serving
```

### Step 3: Document Required Secrets

Create `ci-cd/README.md`:

```markdown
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
```

### Step 4: Copy Workflows to Project Root

```bash
# Create .github/workflows in project root
mkdir -p .github/workflows
cp ci-cd/.github/workflows/*.yaml .github/workflows/
```

---

## Validation Checklist

- [ ] CI workflow created
- [ ] CD workflow created
- [ ] Secrets documented
- [ ] Workflows copied to .github/workflows

---

## Next Steps

Proceed to **Prompt 20: Create User Guide**
