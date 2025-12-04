# Prompt 21: Create Admin Guide Documentation

## Context

User Guide is complete. Now we create administrator documentation.

**Previous Work:** User Guide (Prompt 20)

## Objectives

1. Create comprehensive Admin Guide
2. Document operational procedures
3. Create runbooks
4. Document troubleshooting

## Actions

### Step 1: Create Admin Guide

Create `docs/08-admin-guide.md`:

```markdown
# LLM API Administrator Guide

## Infrastructure Overview

### Architecture Summary
- **Cloud:** AWS (us-east-1)
- **Orchestration:** EKS 1.29
- **Model Server:** vLLM with Mistral 7B
- **GPU:** NVIDIA A10G (g5.xlarge Spot)

### Access Requirements
- AWS Console access
- kubectl configured
- Helm 3.x installed

## Deployment Procedures

### Initial Deployment
```bash
# 1. Apply Terraform
cd infrastructure/terraform
terraform apply

# 2. Configure kubectl
aws eks update-kubeconfig --name llm-eks-dev --region us-east-1

# 3. Deploy application
helm upgrade --install llm-api helm/llm-api \
    -n llm-serving \
    -f helm/llm-api/values-deploy.yaml
```

### Rolling Update
```bash
# Update image tag
helm upgrade llm-api helm/llm-api \
    -n llm-serving \
    --set images.apiGateway.tag=NEW_TAG \
    --wait
```

### Rollback
```bash
# List releases
helm history llm-api -n llm-serving

# Rollback to previous
helm rollback llm-api -n llm-serving

# Rollback to specific revision
helm rollback llm-api 2 -n llm-serving
```

## Scaling Configuration

### Manual Scaling
```bash
# Scale vLLM replicas
kubectl scale deployment vllm-server -n llm-serving --replicas=2

# Scale API Gateway
kubectl scale deployment api-gateway -n llm-serving --replicas=3
```

### HPA Configuration
```bash
# View HPA status
kubectl get hpa -n llm-serving

# Edit HPA
kubectl edit hpa vllm-server-hpa -n llm-serving
```

### GPU Node Scaling
- Managed by Cluster Autoscaler
- Min: 0, Max: 2
- Scale-up trigger: Pending GPU pods
- Scale-down: 10 minutes idle

## Monitoring

### Grafana Access
- URL: https://grafana.enjimenez.com
- Default: admin/admin

### Key Dashboards
1. LLM Performance
2. GPU Metrics
3. Kubernetes Overview

### Prometheus Queries
```promql
# Request rate
rate(api_requests_total[5m])

# P99 Latency
histogram_quantile(0.99, rate(api_request_latency_seconds_bucket[5m]))

# GPU Memory
DCGM_FI_DEV_FB_USED / DCGM_FI_DEV_FB_FREE
```

## Troubleshooting

### Pod Not Starting
```bash
kubectl describe pod <pod-name> -n llm-serving
kubectl logs <pod-name> -n llm-serving
```

### GPU Node Issues
```bash
kubectl describe node <gpu-node>
kubectl logs -n gpu-operator -l app=nvidia-device-plugin-daemonset
```

### High Latency
1. Check GPU utilization
2. Check batch queue depth
3. Consider scaling up

### Out of Memory
1. Check model memory usage
2. Reduce max_num_seqs
3. Restart pod to clear cache

## Maintenance

### Certificate Renewal
Certificates auto-renew via ACM.

### Security Updates
```bash
# Update Helm charts
helm repo update
helm upgrade llm-api helm/llm-api -n llm-serving

# Update node AMI
# Handled via node group rolling update
```

### Backup Procedures
- Terraform state: Local (configure remote backend for production)
- Kubernetes secrets: Export before changes
- No persistent data (stateless)

## Cost Management

### View Current Costs
```bash
./scripts/check-costs.sh
```

### Cost Reduction
1. Scale GPU to zero when not needed
2. Use smaller instance for dev
3. Delete unused resources

### Scale to Zero
```bash
kubectl scale deployment vllm-server -n llm-serving --replicas=0
# GPU nodes will scale down after 10 minutes
```

## Security

### Secrets Management
```bash
# View secrets
kubectl get secrets -n llm-serving

# Rotate HuggingFace token
kubectl delete secret hf-token -n llm-serving
kubectl create secret generic hf-token --from-literal=token=NEW_TOKEN -n llm-serving
```

### Network Security
- ALB: Internet-facing with HTTPS
- Services: ClusterIP (internal only)
- Nodes: Private subnets

## Contacts

- Infrastructure: [YOUR_CONTACT]
- On-call: [PAGER_DUTY]
```

### Step 2: Create Runbooks

Create `docs/runbooks/scale-gpu-nodes.md`:

```markdown
# Runbook: Scale GPU Nodes

## Trigger
- Manual request for scaling
- Alert: GPUMemoryHigh

## Procedure

### Scale Up
```bash
# Option 1: Scale deployment (triggers node scaling)
kubectl scale deployment vllm-server -n llm-serving --replicas=2

# Option 2: Modify HPA max
kubectl patch hpa vllm-server-hpa -n llm-serving -p '{"spec":{"maxReplicas":3}}'
```

### Scale Down
```bash
kubectl scale deployment vllm-server -n llm-serving --replicas=1
# Wait 10 minutes for node to scale down
```

## Verification
```bash
kubectl get nodes -l node.kubernetes.io/purpose=gpu
kubectl get pods -n llm-serving
```
```

Create `docs/runbooks/emergency-procedures.md`:

```markdown
# Emergency Procedures

## Service Down

### 1. Check Pod Status
```bash
kubectl get pods -n llm-serving
kubectl describe pod -l app=vllm-server -n llm-serving
```

### 2. Check Logs
```bash
kubectl logs -l app=vllm-server -n llm-serving --tail=100
```

### 3. Restart Pods
```bash
kubectl rollout restart deployment vllm-server -n llm-serving
```

### 4. Scale Down/Up
```bash
kubectl scale deployment vllm-server -n llm-serving --replicas=0
sleep 30
kubectl scale deployment vllm-server -n llm-serving --replicas=1
```

## Complete Outage

### Destroy and Redeploy
```bash
helm uninstall llm-api -n llm-serving
helm install llm-api helm/llm-api -n llm-serving -f helm/llm-api/values-deploy.yaml
```
```

---

## Validation Checklist

- [ ] Admin Guide created
- [ ] Operational procedures documented
- [ ] Runbooks created
- [ ] Troubleshooting guide complete

---

## Next Steps

Proceed to **Prompt 22: Create Final Report**
