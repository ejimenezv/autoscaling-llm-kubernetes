# Cost Analysis - LLM Autoscaling on EKS

## Actual Costs (Nov 29 - Dec 3, 2025)

### Cost Summary by Service

| Service | Nov 29-30 | Dec 1-3 | Total |
|---------|-----------|---------|-------|
| **EKS Control Plane** | $18.60 | $31.20 | $49.80 |
| **EC2 Compute** | $2.56 | $4.18 | $6.74 |
| **EC2 Other (EBS, NAT)** | $1.64 | $2.64 | $4.28 |
| **Load Balancer (ALB)** | $0.68 | $1.17 | $1.85 |
| **VPC (NAT Gateway)** | $0.45 | $0.72 | $1.17 |
| **Route 53** | $0.001 | $1.00 | $1.00 |
| **ECR** | $0.02 | $0.03 | $0.05 |
| **S3** | $0.001 | $0.001 | $0.002 |
| **Total** | **$23.95** | **$40.94** | **$64.89** |

### Daily Cost Breakdown

| Day | Estimated Cost |
|-----|----------------|
| Nov 29 | ~$12.00 |
| Nov 30 | ~$12.00 |
| Dec 1 | ~$13.65 |
| Dec 2 | ~$13.65 |
| Dec 3 | ~$13.65 |

**Average Daily Cost:** ~$13/day with GPU running

## Infrastructure Cost Breakdown

### Compute Costs (per hour)

| Resource | Type | On-Demand | Spot | Hours/Day | Daily Cost |
|----------|------|-----------|------|-----------|------------|
| EKS Control Plane | - | $0.10 | - | 24 | $2.40 |
| System Node | t3.medium | $0.0416 | - | 24 | $1.00 |
| GPU Node | g4dn.xlarge | $0.526 | $0.16-0.26 | Variable | Variable |
| NAT Gateway | - | $0.045 | - | 24 | $1.08 |
| ALB | - | $0.0225 | - | 24 | $0.54 |

### Current Infrastructure

| Component | Count | Type | Status |
|-----------|-------|------|--------|
| EKS Cluster | 1 | - | Running |
| System Nodes | 2 | t3.medium | Running |
| GPU Nodes | 2 | g4dn.xlarge (Spot) | Running (scaled up) |
| vLLM Pods | 2 | - | Running |
| Gateway Pods | 2 | - | Running |

### Storage Costs (per month)

| Resource | Size | Cost/GB | Monthly Cost |
|----------|------|---------|--------------|
| EBS (gp3) | 50GB | $0.08 | $4.00 |
| ECR Storage | ~5GB | $0.10 | $0.50 |

### Data Transfer (estimated)

| Type | Amount | Cost/GB | Monthly Cost |
|------|--------|---------|--------------|
| NAT Gateway Data | 10GB | $0.045 | $0.45 |
| ALB Data | 10GB | $0.008 | $0.08 |

## Cost Scenarios

### Scenario 1: Development (8 hours/day GPU)
```
EKS Control Plane:    $2.40/day × 30 = $72.00
System Nodes (×2):    $2.00/day × 30 = $60.00
GPU Node (Spot):      $0.20/hr × 8hr × 30 = $48.00
NAT Gateway:          $1.08/day × 30 = $32.40
ALB:                  $0.54/day × 30 = $16.20
Storage:              $4.50/month
-----------------------------------------
Total Monthly:        ~$233/month
```

### Scenario 2: Minimum (GPU scaled to zero)
```
EKS Control Plane:    $72.00
System Nodes (×2):    $60.00
NAT Gateway:          $32.40
ALB:                  $16.20
Storage:              $4.50
-----------------------------------------
Total Monthly:        ~$185/month
```

### Scenario 3: Production (24/7 GPU × 2)
```
EKS Control Plane:    $72.00
System Nodes (×2):    $60.00
GPU Nodes (Spot×2):   $0.20/hr × 24hr × 30 × 2 = $288.00
NAT Gateway:          $32.40
ALB:                  $16.20
Storage:              $10.00
-----------------------------------------
Total Monthly:        ~$479/month
```

## Cost per Request Analysis

Based on load testing results (100 users, ~10 min):

| Metric | Value |
|--------|-------|
| Total Requests | 6,215 |
| Duration | ~10 minutes |
| Requests/hour | ~37,000 |
| GPU Cost/hour (Spot) | $0.20 |
| **Cost per 1,000 requests** | **$0.0054** |

### Comparison with Managed Services

| Service | Cost per 1K tokens | Our Solution |
|---------|-------------------|--------------|
| OpenAI GPT-4 | $30-60 | - |
| OpenAI GPT-3.5 | $0.50-2 | - |
| Claude 3 | $3-15 | - |
| **Self-hosted (Mistral-7B)** | - | **~$0.005** |

**Note:** Self-hosted is significantly cheaper for high-volume workloads, but has fixed infrastructure costs regardless of usage.

## Optimization Strategies Implemented

### 1. Spot Instances ✅
- **Savings:** 60-70% on GPU nodes ($0.526 → $0.16-0.26/hr)
- **Risk:** Potential interruption (mitigated by PDB)
- **Status:** Implemented for GPU node group

### 2. Autoscaling ✅
- **Savings:** Only pay for GPU when needed
- **HPA:** Scales pods based on CPU (70% threshold)
- **Cluster Autoscaler:** Scales nodes 0→2
- **Status:** Validated and working

### 3. Efficient Model Configuration ✅
- **Settings:**
  - `max_num_seqs=64` (aggressive batching)
  - `max_num_batched_tokens=8192`
  - `gpu_memory_utilization=0.9`
- **Benefit:** Maximum GPU efficiency

### 4. Single NAT Gateway ✅
- **Savings:** ~$32/month vs multi-AZ NAT
- **Trade-off:** Single AZ for NAT (acceptable for dev)

### 5. Minimal Storage ✅
- **gp3 volumes:** Only 50GB per node
- **ECR cleanup:** Untagged images deleted

## Cost Optimization Opportunities

### Not Yet Implemented

| Optimization | Potential Savings | Complexity |
|--------------|-------------------|------------|
| Scale to zero (HPA min=0) | 100% GPU when idle | Medium |
| Karpenter (vs Cluster Autoscaler) | Faster scaling, better Spot | High |
| Model quantization (AWQ/GPTQ) | Smaller GPU instance | Medium |
| Reserved Instances (1-year) | 40% on base infra | Low |
| Graviton for system nodes | 20% on t4g vs t3 | Low |

### Quick Wins

1. **Set vLLM minReplicas=0** when not actively using
   ```bash
   kubectl patch hpa vllm-server-hpa -n llm-serving \
     --type='json' -p='[{"op": "replace", "path": "/spec/minReplicas", "value": 0}]'
   ```

2. **Scale down manually after testing**
   ```bash
   kubectl scale deployment vllm-server -n llm-serving --replicas=0
   ```

## Cost Monitoring

### AWS Budget Alert (Recommended)
```bash
aws budgets create-budget \
    --account-id $(aws sts get-caller-identity --query Account --output text) \
    --budget '{
        "BudgetName": "llm-eks-budget",
        "BudgetLimit": {"Amount": "100", "Unit": "USD"},
        "BudgetType": "COST",
        "TimeUnit": "MONTHLY"
    }'
```

### Cost Tags Applied
All resources tagged with:
- `Project: llm-eks`
- `Environment: dev`
- `ManagedBy: terraform`

## Recommendations

### Immediate Actions
1. ✅ **Use Spot instances** for GPU nodes (implemented)
2. ⚠️ **Scale to zero** when not testing (manual for now)
3. ⚠️ **Set up billing alerts** at $50 and $100

### Before Production
1. Consider **Reserved Instances** for EKS and base nodes
2. Implement **Karpenter** for better Spot management
3. Add **GPU-based autoscaling** with DCGM metrics
4. Consider **model quantization** for smaller GPU

### After Project
1. Run `terraform destroy` to delete all resources
2. Clean up ECR images
3. Delete Route 53 hosted zone if not needed

## Summary

| Metric | Value |
|--------|-------|
| **Current Daily Cost** | ~$13-15/day |
| **Monthly Projection** | ~$400-450/month |
| **Cost per 1K requests** | ~$0.005 |
| **vs OpenAI GPT-3.5** | ~100x cheaper |
| **Break-even volume** | ~50K requests/month |

The self-hosted solution becomes cost-effective at moderate request volumes compared to API-based LLM services.
