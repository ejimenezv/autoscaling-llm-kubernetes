# Prompt 08: Setup ECR and Push Docker Images

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. Docker images have been built locally.

**Previous Work Completed:**
- Prompts 01-06: Infrastructure deployed
- Prompt 07: Docker images created and built locally

**Files to Reference:**
- `docs/deployed-resources.md` - ECR repository URLs
- Terraform outputs for ECR information

## Objectives

1. Configure ECR authentication
2. Tag Docker images for ECR
3. Push images to ECR repositories
4. Verify images in ECR
5. Create push automation script

## Prerequisites

- Prompt 07 completed successfully
- Docker images built locally
- AWS CLI configured
- ECR repositories created (from Terraform)

## Actions

### Step 1: Get ECR Repository Information

Retrieve ECR information from Terraform:

```bash
cd infrastructure/terraform

# Get ECR URLs
LLM_SERVER_REPO=$(terraform output -raw ecr_llm_server_repository_url)
API_GATEWAY_REPO=$(terraform output -raw ecr_api_gateway_repository_url)
ECR_REGISTRY=$(terraform output -raw ecr_registry_id).dkr.ecr.$(terraform output -raw aws_region).amazonaws.com

echo "LLM Server Repo: $LLM_SERVER_REPO"
echo "API Gateway Repo: $API_GATEWAY_REPO"
echo "ECR Registry: $ECR_REGISTRY"

# Save for later use
cat << EOF > ../../.env.ecr
LLM_SERVER_REPO=$LLM_SERVER_REPO
API_GATEWAY_REPO=$API_GATEWAY_REPO
ECR_REGISTRY=$ECR_REGISTRY
AWS_REGION=$(terraform output -raw aws_region)
AWS_ACCOUNT_ID=$(terraform output -raw account_id)
EOF

cd ../..
```

---

### Step 2: Authenticate to ECR

Login to ECR:

```bash
# Source environment variables
source .env.ecr

# Get ECR login token and authenticate Docker
aws ecr get-login-password --region $AWS_REGION | \
    docker login --username AWS --password-stdin $ECR_REGISTRY

# Expected output: "Login Succeeded"
```

---

### Step 3: Create Push Script

Create `scripts/push-images.sh`:

```bash
#!/bin/bash
# =============================================================================
# Docker Image Push Script
# =============================================================================
# Pushes Docker images to AWS ECR
# =============================================================================

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "=============================================="
echo "Docker Image Push Script"
echo "=============================================="
echo ""

# Load environment variables
if [ -f ".env.ecr" ]; then
    source .env.ecr
else
    echo -e "${RED}Error: .env.ecr not found. Run the ECR setup first.${NC}"
    exit 1
fi

# Configuration
VERSION="${VERSION:-latest}"
LOCAL_PROJECT="llm-eks"

echo "AWS Region: $AWS_REGION"
echo "ECR Registry: $ECR_REGISTRY"
echo "Version: $VERSION"
echo ""

# Function to push image
push_image() {
    local local_name=$1
    local ecr_repo=$2
    local local_tag="${LOCAL_PROJECT}/${local_name}:${VERSION}"
    local ecr_tag="${ecr_repo}:${VERSION}"

    echo -e "${YELLOW}Processing ${local_name}...${NC}"

    # Check if local image exists
    if ! docker image inspect "$local_tag" &> /dev/null; then
        echo -e "${RED}Error: Local image ${local_tag} not found${NC}"
        echo "Run ./scripts/build-images.sh first"
        return 1
    fi

    # Tag for ECR
    echo "  Tagging: $local_tag -> $ecr_tag"
    docker tag "$local_tag" "$ecr_tag"

    # Push to ECR
    echo "  Pushing to ECR..."
    docker push "$ecr_tag"

    if [ $? -eq 0 ]; then
        echo -e "${GREEN}  ✓ Successfully pushed ${ecr_tag}${NC}"
    else
        echo -e "${RED}  ✗ Failed to push ${ecr_tag}${NC}"
        return 1
    fi

    # Also tag and push as 'latest' if VERSION is not 'latest'
    if [ "$VERSION" != "latest" ]; then
        local ecr_latest="${ecr_repo}:latest"
        docker tag "$local_tag" "$ecr_latest"
        docker push "$ecr_latest"
        echo -e "${GREEN}  ✓ Also pushed as latest${NC}"
    fi
}

# Authenticate to ECR
echo "=== Authenticating to ECR ==="
aws ecr get-login-password --region $AWS_REGION | \
    docker login --username AWS --password-stdin $ECR_REGISTRY

if [ $? -ne 0 ]; then
    echo -e "${RED}Failed to authenticate to ECR${NC}"
    exit 1
fi
echo -e "${GREEN}✓ ECR authentication successful${NC}"
echo ""

# Push LLM Server
echo "=== Pushing LLM Server ==="
push_image "llm-server" "$LLM_SERVER_REPO"
echo ""

# Push API Gateway
echo "=== Pushing API Gateway ==="
push_image "api-gateway" "$API_GATEWAY_REPO"
echo ""

# Verify images in ECR
echo "=== Verifying Images in ECR ==="

echo "LLM Server images:"
aws ecr describe-images --repository-name llm-eks-dev/llm-server --region $AWS_REGION \
    --query 'imageDetails[*].[imageTags,imagePushedAt]' --output table 2>/dev/null || \
    echo "  Could not list images (repository may have different name)"

echo ""
echo "API Gateway images:"
aws ecr describe-images --repository-name llm-eks-dev/api-gateway --region $AWS_REGION \
    --query 'imageDetails[*].[imageTags,imagePushedAt]' --output table 2>/dev/null || \
    echo "  Could not list images (repository may have different name)"

echo ""
echo "=============================================="
echo -e "${GREEN}All images pushed successfully!${NC}"
echo "=============================================="
echo ""
echo "Image URLs:"
echo "  LLM Server:  ${LLM_SERVER_REPO}:${VERSION}"
echo "  API Gateway: ${API_GATEWAY_REPO}:${VERSION}"
```

Make executable:
```bash
chmod +x scripts/push-images.sh
```

---

### Step 4: Push Images to ECR

Execute the push:

```bash
# Push images
./scripts/push-images.sh

# Or push with a specific version
VERSION=v1.0.0 ./scripts/push-images.sh
```

**Expected Output:**
```
=== Authenticating to ECR ===
Login Succeeded
✓ ECR authentication successful

=== Pushing LLM Server ===
Processing llm-server...
  Tagging: llm-eks/llm-server:latest -> XXXXXXXXX.dkr.ecr.us-east-1.amazonaws.com/llm-eks-dev/llm-server:latest
  Pushing to ECR...
  ✓ Successfully pushed ...

=== Pushing API Gateway ===
Processing api-gateway...
  Tagging: llm-eks/api-gateway:latest -> XXXXXXXXX.dkr.ecr.us-east-1.amazonaws.com/llm-eks-dev/api-gateway:latest
  Pushing to ECR...
  ✓ Successfully pushed ...

All images pushed successfully!
```

---

### Step 5: Verify Images in ECR

Verify images were pushed correctly:

```bash
# List LLM Server images
aws ecr describe-images \
    --repository-name llm-eks-dev/llm-server \
    --region us-east-1 \
    --query 'imageDetails[*].{Tags:imageTags,Size:imageSizeInBytes,Pushed:imagePushedAt}' \
    --output table

# List API Gateway images
aws ecr describe-images \
    --repository-name llm-eks-dev/api-gateway \
    --region us-east-1 \
    --query 'imageDetails[*].{Tags:imageTags,Size:imageSizeInBytes,Pushed:imagePushedAt}' \
    --output table

# Check for vulnerabilities (ECR scan results)
aws ecr describe-image-scan-findings \
    --repository-name llm-eks-dev/api-gateway \
    --image-id imageTag=latest \
    --region us-east-1 \
    --query 'imageScanFindings.findingSeverityCounts'
```

---

### Step 6: Create Image Pull Secret (Optional)

If using private ECR with IRSA, create a pull secret:

```bash
# Create ECR pull secret for Kubernetes
# Note: With IRSA configured, this may not be necessary

kubectl create secret docker-registry ecr-secret \
    --docker-server=$ECR_REGISTRY \
    --docker-username=AWS \
    --docker-password=$(aws ecr get-login-password --region $AWS_REGION) \
    --namespace=llm-serving

# Verify secret
kubectl get secret ecr-secret -n llm-serving
```

**Note:** EKS nodes with the proper IAM role can pull from ECR without explicit secrets.

---

### Step 7: Update ConfigMaps with Image URLs

Create `kubernetes/base/configmaps.yaml`:

```yaml
# =============================================================================
# ConfigMaps
# =============================================================================
# Configuration for LLM serving components
# =============================================================================

---
apiVersion: v1
kind: ConfigMap
metadata:
  name: llm-config
  namespace: llm-serving
data:
  # vLLM Configuration
  MODEL_NAME: "mistralai/Mistral-7B-Instruct-v0.2"
  QUANTIZATION: "bitsandbytes"
  MAX_MODEL_LEN: "4096"
  GPU_MEMORY_UTILIZATION: "0.9"
  MAX_NUM_BATCHED_TOKENS: "8192"
  MAX_NUM_SEQS: "64"
  TRUST_REMOTE_CODE: "true"

---
apiVersion: v1
kind: ConfigMap
metadata:
  name: api-gateway-config
  namespace: llm-serving
data:
  # API Gateway Configuration
  VLLM_HOST: "vllm-server"
  VLLM_PORT: "8000"
  MAX_RETRIES: "3"
  TIMEOUT: "120"
  LOG_LEVEL: "INFO"
```

Apply configmaps:
```bash
kubectl apply -f kubernetes/base/configmaps.yaml
kubectl get configmap -n llm-serving
```

---

### Step 8: Create Image Reference File

Create a file to track image versions:

Create `kubernetes/base/images.yaml`:

```yaml
# =============================================================================
# Image References
# =============================================================================
# Central location for all container image references
# Update these values when pushing new image versions
# =============================================================================

# To use these values, reference them in deployments or use kustomize
# Example: image: ${LLM_SERVER_IMAGE}

images:
  llm-server:
    repository: "${ECR_REGISTRY}/llm-eks-dev/llm-server"
    tag: "latest"
    pullPolicy: "Always"

  api-gateway:
    repository: "${ECR_REGISTRY}/llm-eks-dev/api-gateway"
    tag: "latest"
    pullPolicy: "Always"

# Actual values (update after terraform output):
# llm-server: XXXXXXXXX.dkr.ecr.us-east-1.amazonaws.com/llm-eks-dev/llm-server:latest
# api-gateway: XXXXXXXXX.dkr.ecr.us-east-1.amazonaws.com/llm-eks-dev/api-gateway:latest
```

---

### Step 9: Update Deployment Log

Update `docs/deployment-log.md`:

```markdown
## Prompt 08: Setup ECR and Push Docker Images

**Date:** [CURRENT TIMESTAMP]
**Status:** Completed

### ECR Configuration

#### Repository URLs
- LLM Server: `[ACCOUNT].dkr.ecr.us-east-1.amazonaws.com/llm-eks-dev/llm-server`
- API Gateway: `[ACCOUNT].dkr.ecr.us-east-1.amazonaws.com/llm-eks-dev/api-gateway`

### Images Pushed

| Image | Tag | Size | Pushed At |
|-------|-----|------|-----------|
| llm-server | latest | [SIZE] | [TIMESTAMP] |
| api-gateway | latest | [SIZE] | [TIMESTAMP] |

### Security Scan Results
[Include ECR scan findings summary]

### Files Created
- `.env.ecr` - ECR environment variables
- `scripts/push-images.sh` - Image push script
- `kubernetes/base/configmaps.yaml` - Application config
- `kubernetes/base/images.yaml` - Image references

### Verification
```
✓ ECR authentication successful
✓ LLM Server image pushed
✓ API Gateway image pushed
✓ Images verified in ECR console
```

### Notes
[Any issues or observations]
```

---

## Validation Checklist

After completing this prompt, verify:

- [ ] `.env.ecr` file created with ECR URLs
- [ ] ECR authentication succeeds
- [ ] `scripts/push-images.sh` exists and is executable
- [ ] LLM Server image pushed to ECR
- [ ] API Gateway image pushed to ECR
- [ ] Images visible in AWS Console > ECR
- [ ] `kubernetes/base/configmaps.yaml` created
- [ ] ConfigMaps applied to cluster

### Verification Commands

```bash
# Check ECR authentication
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin $(cat .env.ecr | grep ECR_REGISTRY | cut -d= -f2)

# List images in ECR
aws ecr describe-images --repository-name llm-eks-dev/llm-server --region us-east-1
aws ecr describe-images --repository-name llm-eks-dev/api-gateway --region us-east-1

# Check configmaps
kubectl get configmap -n llm-serving
```

---

## Deliverables

| File | Purpose | Status |
|------|---------|--------|
| `.env.ecr` | ECR environment variables | Created |
| `scripts/push-images.sh` | Image push automation | Created |
| `kubernetes/base/configmaps.yaml` | Application configuration | Created |
| `kubernetes/base/images.yaml` | Image references | Created |

---

## Next Steps

Proceed to **Prompt 09: Create Kubernetes Manifests for LLM Deployment**

The next prompt will:
1. Create vLLM deployment manifest
2. Create API Gateway deployment manifest
3. Configure services and HPA
4. Set up pod disruption budgets
