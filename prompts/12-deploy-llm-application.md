# Prompt 12: Deploy LLM Application to EKS

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. The Helm chart is ready for deployment.

**Previous Work Completed:**
- Prompts 01-10: Infrastructure, images, manifests
- Prompt 11: Helm chart created

**COST WARNING:** This prompt will deploy GPU pods, which will trigger GPU node scaling. GPU nodes cost ~$0.50-1.00/hour.

## Objectives

1. Prepare deployment values with actual ECR URLs
2. Create HuggingFace token secret
3. Deploy application using Helm
4. Monitor GPU node scaling
5. Verify deployment health

## Prerequisites

- Prompt 11 completed
- Helm chart validated
- ECR images pushed
- HuggingFace token (optional but recommended)

## Actions

### Step 1: Prepare Environment Variables

```bash
# Source ECR variables
source .env.ecr

# Get ACM certificate ARN
cd infrastructure/terraform
ACM_CERT_ARN=$(terraform output -raw acm_certificate_arn)
cd ../..

# Verify values
echo "ECR Registry: $ECR_REGISTRY"
echo "LLM Server Repo: $LLM_SERVER_REPO"
echo "API Gateway Repo: $API_GATEWAY_REPO"
echo "ACM Certificate: $ACM_CERT_ARN"
```

### Step 2: Create HuggingFace Token Secret

```bash
# Create namespace if not exists
kubectl create namespace llm-serving --dry-run=client -o yaml | kubectl apply -f -

# Create HuggingFace token secret
# Replace YOUR_HF_TOKEN with your actual token (or leave empty if using public models)
kubectl create secret generic hf-token \
    --from-literal=token=YOUR_HF_TOKEN \
    --namespace=llm-serving \
    --dry-run=client -o yaml | kubectl apply -f -

# Verify secret
kubectl get secret hf-token -n llm-serving
```

### Step 3: Update Values File with Actual URLs

Create `helm/llm-api/values-deploy.yaml`:

```yaml
# Deployment values with actual ECR URLs
# This file is generated - do not commit secrets!

images:
  llmServer:
    repository: "${LLM_SERVER_REPO}"
    tag: "latest"
  apiGateway:
    repository: "${API_GATEWAY_REPO}"
    tag: "latest"

ingress:
  host: "llm-api.enjimenez.com"
  tls:
    enabled: true
    certificateArn: "${ACM_CERT_ARN}"
```

Generate with actual values:
```bash
cat << EOF > helm/llm-api/values-deploy.yaml
images:
  llmServer:
    repository: "$LLM_SERVER_REPO"
    tag: "latest"
  apiGateway:
    repository: "$API_GATEWAY_REPO"
    tag: "latest"

ingress:
  host: "llm-api.enjimenez.com"
  tls:
    enabled: true
    certificateArn: "$ACM_CERT_ARN"
EOF

# Verify
cat helm/llm-api/values-deploy.yaml
```

### Step 4: Deploy with Helm

```bash
# Create priority classes first (if not exists)
kubectl apply -f kubernetes/base/priority-classes.yaml

# Deploy the application
helm upgrade --install llm-api ./helm/llm-api \
    --namespace llm-serving \
    --create-namespace \
    -f helm/llm-api/values.yaml \
    -f helm/llm-api/values-deploy.yaml \
    --wait \
    --timeout 15m

# Check deployment status
helm status llm-api -n llm-serving
```

### Step 5: Monitor GPU Node Scaling

Open multiple terminals to monitor:

**Terminal 1 - Watch Pods:**
```bash
kubectl get pods -n llm-serving -w
```

**Terminal 2 - Watch Nodes:**
```bash
kubectl get nodes -w
```

**Terminal 3 - Watch Events:**
```bash
kubectl get events -n llm-serving --sort-by='.lastTimestamp' -w
```

**Terminal 4 - Cluster Autoscaler Logs:**
```bash
kubectl logs -n kube-system -l app.kubernetes.io/name=cluster-autoscaler -f --tail=50
```

### Step 6: Check Deployment Status

```bash
# Check all resources
kubectl get all -n llm-serving

# Check pod status
kubectl get pods -n llm-serving -o wide

# Check HPA status
kubectl get hpa -n llm-serving

# Check ingress status
kubectl get ingress -n llm-serving

# Describe vLLM pod for details
kubectl describe pod -n llm-serving -l app=vllm-server
```

### Step 7: Wait for Model Loading

The vLLM server needs time to download and load the model:

```bash
# Watch vLLM logs for model loading progress
kubectl logs -n llm-serving -l app=vllm-server -f

# Expected log messages:
# - "Downloading model..."
# - "Loading model weights..."
# - "Model loaded successfully"
# - "Starting API server..."
```

### Step 8: Verify Health Endpoints

Once pods are running:

```bash
# Port-forward to test locally
kubectl port-forward svc/api-gateway 8080:80 -n llm-serving &

# Test health endpoint
curl http://localhost:8080/health

# Test models endpoint
curl http://localhost:8080/v1/models

# Stop port-forward
kill %1
```

### Step 9: Verify External Access

```bash
# Get ALB hostname
./scripts/get-ingress-url.sh

# Test external endpoint (after DNS propagation)
curl https://llm-api.enjimenez.com/health

# If DNS not propagated, use ALB directly
ALB_HOSTNAME=$(kubectl get ingress llm-api-ingress -n llm-serving -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
curl -H "Host: llm-api.enjimenez.com" http://$ALB_HOSTNAME/health
```

### Step 10: Test LLM Inference

```bash
# Test chat completion
curl -X POST https://llm-api.enjimenez.com/v1/chat/completions \
    -H "Content-Type: application/json" \
    -d '{
        "model": "mistralai/Mistral-7B-Instruct-v0.2",
        "messages": [
            {"role": "user", "content": "Hello, what is Kubernetes?"}
        ],
        "max_tokens": 100
    }'
```

### Step 11: Create Deployment Verification Script

Create `scripts/verify-deployment.sh`:

```bash
#!/bin/bash
echo "=============================================="
echo "LLM API Deployment Verification"
echo "=============================================="

# Check pods
echo ""
echo "=== Pod Status ==="
kubectl get pods -n llm-serving

# Check services
echo ""
echo "=== Services ==="
kubectl get svc -n llm-serving

# Check HPA
echo ""
echo "=== HPA Status ==="
kubectl get hpa -n llm-serving

# Check ingress
echo ""
echo "=== Ingress Status ==="
kubectl get ingress -n llm-serving

# Check nodes
echo ""
echo "=== GPU Nodes ==="
kubectl get nodes -l node.kubernetes.io/purpose=gpu

# Health check
echo ""
echo "=== Health Check ==="
kubectl port-forward svc/api-gateway 8080:80 -n llm-serving &
PF_PID=$!
sleep 3
curl -s http://localhost:8080/health | jq . || echo "Health check failed"
kill $PF_PID 2>/dev/null

echo ""
echo "=============================================="
```

Make executable:
```bash
chmod +x scripts/verify-deployment.sh
./scripts/verify-deployment.sh
```

### Step 12: Update Deployment Log

```markdown
## Prompt 12: Deploy LLM Application to EKS

**Date:** [CURRENT TIMESTAMP]
**Status:** Completed

### Deployment Summary
- Helm Release: llm-api
- Namespace: llm-serving
- GPU Node: [STATUS]

### Pod Status
| Pod | Status | Node | GPU |
|-----|--------|------|-----|
| vllm-server-xxx | Running | gpu-node | 1 |
| api-gateway-xxx | Running | system-node | 0 |

### Timing
- GPU Node Provision: ~X minutes
- Model Download: ~X minutes
- Total Startup: ~X minutes

### Endpoints
- Health: https://llm-api.enjimenez.com/health
- API: https://llm-api.enjimenez.com/v1/chat/completions
```

---

## Validation Checklist

- [ ] HuggingFace token secret created
- [ ] Helm deployment successful
- [ ] GPU node scaled up
- [ ] vLLM pod running
- [ ] API Gateway pods running
- [ ] Ingress created with ALB
- [ ] Health endpoint responds
- [ ] LLM inference working

---

## Troubleshooting

### GPU Node Not Scaling
```bash
# Check cluster autoscaler logs
kubectl logs -n kube-system -l app.kubernetes.io/name=cluster-autoscaler --tail=100

# Check node group status
aws eks describe-nodegroup --cluster-name llm-eks-dev --nodegroup-name llm-eks-dev-gpu --region us-east-1
```

### Pod Stuck in Pending
```bash
kubectl describe pod -n llm-serving -l app=vllm-server
# Look for events section
```

### Model Download Timeout
```bash
# Check HuggingFace token
kubectl get secret hf-token -n llm-serving -o yaml

# Check pod logs
kubectl logs -n llm-serving -l app=vllm-server
```

---

## Next Steps

Proceed to **Prompt 13: Validate API Functionality**
