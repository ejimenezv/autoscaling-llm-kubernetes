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