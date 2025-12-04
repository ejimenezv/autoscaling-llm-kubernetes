# Prompt 18: Cost Analysis and Optimization

## Context

Autoscaling is validated. Now we analyze costs and document optimization strategies.

**Previous Work:** Autoscaling validated (Prompt 17)

## Objectives

1. Calculate actual infrastructure costs
2. Analyze cost per request
3. Document optimization strategies
4. Create cost projection scenarios

## Actions

### Step 1: Get AWS Cost Data

```bash
# Get cost for the last 7 days
aws ce get-cost-and-usage \
    --time-period Start=$(date -d '7 days ago' +%Y-%m-%d),End=$(date +%Y-%m-%d) \
    --granularity DAILY \
    --metrics "BlendedCost" "UnblendedCost" \
    --group-by Type=DIMENSION,Key=SERVICE \
    --filter '{
        "Tags": {
            "Key": "Project",
            "Values": ["llm-eks"]
        }
    }' \
    --output json > docs/cost-data.json
```

### Step 2: Create Cost Analysis Document

Create `docs/05-cost-analysis.md`:

```markdown
# Cost Analysis - LLM Autoscaling on EKS

## Infrastructure Cost Breakdown

### Compute Costs (per hour)

| Resource | Type | On-Demand | Spot | Hours/Day | Daily Cost |
|----------|------|-----------|------|-----------|------------|
| EKS Control Plane | - | $0.10 | - | 24 | $2.40 |
| System Node | t3.medium | $0.0416 | - | 24 | $1.00 |
| GPU Node | g5.xlarge | $1.006 | $0.50 | Variable | Variable |
| NAT Gateway | - | $0.045 | - | 24 | $1.08 |
| ALB | - | $0.0225 | - | 24 | $0.54 |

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
System Node:          $1.00/day × 30 = $30.00
GPU Node (Spot):      $0.50/hr × 8hr × 30 = $120.00
NAT Gateway:          $1.08/day × 30 = $32.40
ALB:                  $0.54/day × 30 = $16.20
Storage:              $4.50/month
-----------------------------------------
Total Monthly:        ~$275/month
```

### Scenario 2: Minimum (no GPU, scaled to zero)
```
EKS Control Plane:    $72.00
System Node:          $30.00
NAT Gateway:          $32.40
ALB:                  $16.20
Storage:              $4.50
-----------------------------------------
Total Monthly:        ~$155/month
```

### Scenario 3: Production (24/7 GPU)
```
EKS Control Plane:    $72.00
System Node × 2:      $60.00
GPU Node (Spot) × 2:  $720.00
NAT Gateway:          $32.40
ALB:                  $16.20
Storage:              $10.00
-----------------------------------------
Total Monthly:        ~$910/month
```

## Cost per Request Analysis

Based on load testing results:

| Metric | Value |
|--------|-------|
| Requests/hour | XXX |
| GPU hours used | X |
| Cost per hour | $X.XX |
| **Cost per 1000 requests** | **$X.XX** |

## Optimization Strategies

### 1. Spot Instances (Implemented)
- **Savings:** 50-60% on GPU nodes
- **Risk:** Potential interruption (mitigated by PDB)
- **Implementation:** Node group configured for SPOT

### 2. Scale to Zero (Implemented)
- **Savings:** 100% GPU cost when idle
- **Trade-off:** Cold start latency (~5 min)
- **Implementation:** Min replicas = 0

### 3. Quantization (Implemented)
- **Savings:** Uses INT8 instead of FP16
- **Benefit:** Fits on smaller GPU, faster inference
- **Trade-off:** Minimal quality loss (<1%)

### 4. Aggressive Batching (Implemented)
- **Settings:** max_num_seqs=64, max_num_batched_tokens=8192
- **Benefit:** Better GPU utilization
- **Trade-off:** Slightly higher latency

### 5. Single NAT Gateway (Implemented)
- **Savings:** ~$32/month vs multi-AZ
- **Trade-off:** Single point of failure
- **Acceptable for:** Development/staging

### 6. Minimal Logging (Implemented)
- **Savings:** ~$10-20/month
- **Trade-off:** Less debugging capability
- **Implementation:** CloudWatch logs disabled

## Cost Monitoring

### AWS Budgets Alert (Recommended)
```bash
# Create budget alert at $100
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
- Project: llm-eks
- Environment: dev
- ManagedBy: terraform

## Recommendations

1. **Keep GPU nodes scaled to zero** when not actively testing
2. **Use Spot instances** for all GPU workloads
3. **Set up billing alerts** at $50 and $100
4. **Delete resources promptly** after project completion
5. **Consider Reserved Instances** for production (1-year: 40% savings)
```

### Step 3: Create Cost Tracking Script

Create `scripts/check-costs.sh`:

```bash
#!/bin/bash
echo "=============================================="
echo "AWS Cost Summary"
echo "=============================================="

# Get costs for last 7 days
aws ce get-cost-and-usage \
    --time-period Start=$(date -d '7 days ago' +%Y-%m-%d),End=$(date +%Y-%m-%d) \
    --granularity DAILY \
    --metrics "BlendedCost" \
    --group-by Type=DIMENSION,Key=SERVICE \
    --output table

echo ""
echo "To minimize costs:"
echo "1. Scale GPU nodes to zero when not testing"
echo "2. Run cleanup (Prompt 24) when done"
```

---

## Validation Checklist

- [ ] Cost data collected from AWS
- [ ] Cost breakdown documented
- [ ] Cost scenarios calculated
- [ ] Optimization strategies documented
- [ ] Cost per request calculated

---

## Next Steps

Proceed to **Prompt 19: Create CI/CD Pipeline**
