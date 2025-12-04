# Prompt 05: Deploy AWS Infrastructure

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. All Terraform configuration is now complete and validated.

**Previous Work Completed:**
- Prompt 01: Project structure and documentation
- Prompt 02: VPC and networking Terraform configuration
- Prompt 03: EKS cluster, IAM, and node groups configuration
- Prompt 04: Route53, SSL, ECR, and Helm releases configuration

**Files to Reference:**
- `infrastructure/terraform/terraform.tfvars` - Configuration values
- `infrastructure/terraform/outputs.tf` - Expected outputs
- All `.tf` files in `infrastructure/terraform/`

## Objectives

1. Verify Route53 hosted zone exists
2. Apply Terraform configuration
3. Configure kubectl access to EKS
4. Validate cluster deployment
5. Document all resources created

## Prerequisites

- All Terraform files created and validated (Prompts 02-04)
- `terraform validate` passes successfully
- AWS CLI configured with appropriate permissions
- Route53 hosted zone for domain exists

**COST WARNING:** This prompt will deploy AWS resources and begin incurring costs. Estimated minimum cost: ~$5/day without GPU nodes.

## Actions

### Step 1: Pre-Deployment Verification

Execute these checks before deploying:

```bash
# Navigate to terraform directory
cd infrastructure/terraform

# Verify AWS credentials
aws sts get-caller-identity

# Check Route53 hosted zone exists
aws route53 list-hosted-zones --query "HostedZones[?Name=='enjimenez.com.'].Id" --output text

# If the above returns empty, you need to create the hosted zone first:
# aws route53 create-hosted-zone --name enjimenez.com --caller-reference $(date +%s)

# Verify terraform state
terraform init
terraform validate

# Review the plan one more time
terraform plan -out=deploy.tfplan

# Count resources to be created
terraform show -no-color deploy.tfplan | grep "will be created" | wc -l
```

**Expected Output:**
- AWS identity confirmed
- Route53 zone ID returned (e.g., /hostedzone/Z1234567890)
- Terraform validation succeeds
- ~40-50 resources planned for creation

**If Route53 zone doesn't exist, STOP and create it first:**
```bash
# Create hosted zone
aws route53 create-hosted-zone --name enjimenez.com --caller-reference "llm-eks-$(date +%s)"

# Get nameservers
aws route53 get-hosted-zone --id <ZONE_ID> --query "DelegationSet.NameServers"

# Update your domain registrar with these nameservers
```

---

### Step 2: Apply Terraform Configuration

**IMPORTANT:** This step will create AWS resources and incur costs.

```bash
cd infrastructure/terraform

# Apply the terraform configuration
# The -auto-approve flag skips the confirmation prompt
# Remove it if you want to review before applying
terraform apply deploy.tfplan

# Or apply directly (will prompt for confirmation)
terraform apply
```

**Expected Duration:** 15-25 minutes
- EKS cluster creation: ~10-15 minutes
- Node groups: ~5 minutes
- ACM certificate validation: ~2-5 minutes
- Helm releases: ~2-3 minutes

**Monitor Progress:**
The apply will output progress. Key milestones:
1. VPC and networking created (first 2-3 minutes)
2. EKS cluster created (10-15 minutes total)
3. Node groups created (15-20 minutes total)
4. Addons and Helm releases (20-25 minutes total)

---

### Step 3: Capture Terraform Outputs

After successful apply, capture all outputs:

```bash
# Get all outputs
terraform output

# Save outputs to a file for reference
terraform output -json > ../../docs/terraform-outputs.json

# Get specific important outputs
echo "EKS Cluster Name: $(terraform output -raw eks_cluster_name)"
echo "EKS Endpoint: $(terraform output -raw eks_cluster_endpoint)"
echo "API Domain: $(terraform output -raw api_domain)"
echo "ECR LLM Server: $(terraform output -raw ecr_llm_server_repository_url)"
echo "ECR API Gateway: $(terraform output -raw ecr_api_gateway_repository_url)"
echo ""
echo "Kubeconfig Command:"
terraform output -raw kubeconfig_command
```

---

### Step 4: Configure kubectl Access

Configure kubectl to access the EKS cluster:

```bash
# Update kubeconfig
aws eks update-kubeconfig --name llm-eks-dev --region us-east-1

# Verify the context is set correctly
kubectl config current-context

# Test cluster access
kubectl cluster-info

# Get cluster version
kubectl version --short
```

**Expected Output:**
```
Kubernetes control plane is running at https://XXXXXXXXXX.gr7.us-east-1.eks.amazonaws.com
CoreDNS is running at https://XXXXXXXXXX.gr7.us-east-1.eks.amazonaws.com/api/v1/namespaces/kube-system/services/kube-dns:dns/proxy
```

---

### Step 5: Validate Cluster Components

Verify all cluster components are running:

```bash
# Check nodes
kubectl get nodes -o wide

# Expected: 1 system node (t3.medium), 0 GPU nodes (scaled to zero)

# Check system pods
kubectl get pods -n kube-system

# Check addon status
kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller
kubectl get pods -n kube-system -l app.kubernetes.io/name=external-dns
kubectl get pods -n kube-system -l app.kubernetes.io/name=cluster-autoscaler
kubectl get pods -n kube-system -l k8s-app=metrics-server

# Check EKS addons
kubectl get pods -n kube-system -l k8s-app=kube-dns
kubectl get pods -n kube-system -l k8s-app=aws-node

# Check all namespaces
kubectl get ns
```

**Expected Status:**
- All pods in `Running` state
- 1 node showing `Ready`
- kube-system namespace has all controllers running

---

### Step 6: Verify ACM Certificate Status

Check that certificates are validated:

```bash
# Check API certificate
aws acm describe-certificate \
  --certificate-arn $(terraform output -raw acm_certificate_arn) \
  --query "Certificate.Status" \
  --output text

# Check Grafana certificate
aws acm describe-certificate \
  --certificate-arn $(terraform output -raw grafana_certificate_arn) \
  --query "Certificate.Status" \
  --output text
```

**Expected Output:** `ISSUED`

If status is `PENDING_VALIDATION`:
```bash
# Check DNS validation records
aws route53 list-resource-record-sets \
  --hosted-zone-id $(aws route53 list-hosted-zones --query "HostedZones[?Name=='enjimenez.com.'].Id" --output text) \
  --query "ResourceRecordSets[?Type=='CNAME']"
```

---

### Step 7: Verify ECR Repositories

Verify ECR repositories are created:

```bash
# List repositories
aws ecr describe-repositories --query "repositories[?contains(repositoryName, 'llm-eks')]"

# Test ECR login
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin $(terraform output -raw ecr_registry_id).dkr.ecr.us-east-1.amazonaws.com

# Expected: "Login Succeeded"
```

---

### Step 8: Create Cluster Validation Script

Create `scripts/validate-cluster.sh`:

```bash
#!/bin/bash

# =============================================================================
# EKS Cluster Validation Script
# =============================================================================
# Validates that the EKS cluster is properly deployed and functional
# =============================================================================

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "=============================================="
echo "EKS Cluster Validation"
echo "=============================================="
echo ""

CLUSTER_NAME="${1:-llm-eks-dev}"
REGION="${2:-us-east-1}"

# Check kubectl context
echo "Checking kubectl context..."
CURRENT_CONTEXT=$(kubectl config current-context)
if [[ "$CURRENT_CONTEXT" == *"$CLUSTER_NAME"* ]]; then
    echo -e "${GREEN}✓${NC} kubectl context is correct: $CURRENT_CONTEXT"
else
    echo -e "${YELLOW}⚠${NC} kubectl context may be incorrect: $CURRENT_CONTEXT"
    echo "  Expected context containing: $CLUSTER_NAME"
fi

# Check cluster connectivity
echo ""
echo "Checking cluster connectivity..."
if kubectl cluster-info &> /dev/null; then
    echo -e "${GREEN}✓${NC} Cluster is accessible"
else
    echo -e "${RED}✗${NC} Cannot connect to cluster"
    exit 1
fi

# Check nodes
echo ""
echo "Checking nodes..."
NODE_COUNT=$(kubectl get nodes --no-headers 2>/dev/null | wc -l)
READY_NODES=$(kubectl get nodes --no-headers 2>/dev/null | grep -c "Ready" || echo "0")
echo "  Total nodes: $NODE_COUNT"
echo "  Ready nodes: $READY_NODES"

if [ "$READY_NODES" -ge 1 ]; then
    echo -e "${GREEN}✓${NC} At least one node is Ready"
else
    echo -e "${RED}✗${NC} No nodes are Ready"
fi

# Check critical pods
echo ""
echo "Checking critical system pods..."

check_pods() {
    local namespace=$1
    local label=$2
    local name=$3

    RUNNING=$(kubectl get pods -n $namespace -l "$label" --no-headers 2>/dev/null | grep -c "Running" || echo "0")
    TOTAL=$(kubectl get pods -n $namespace -l "$label" --no-headers 2>/dev/null | wc -l)

    if [ "$RUNNING" -eq "$TOTAL" ] && [ "$TOTAL" -gt 0 ]; then
        echo -e "${GREEN}✓${NC} $name: $RUNNING/$TOTAL running"
    elif [ "$TOTAL" -eq 0 ]; then
        echo -e "${YELLOW}⚠${NC} $name: No pods found"
    else
        echo -e "${RED}✗${NC} $name: $RUNNING/$TOTAL running"
    fi
}

check_pods "kube-system" "k8s-app=kube-dns" "CoreDNS"
check_pods "kube-system" "app.kubernetes.io/name=aws-load-balancer-controller" "AWS LB Controller"
check_pods "kube-system" "app.kubernetes.io/name=external-dns" "External DNS"
check_pods "kube-system" "app.kubernetes.io/name=cluster-autoscaler" "Cluster Autoscaler"
check_pods "kube-system" "k8s-app=metrics-server" "Metrics Server"

# Check EKS addons
echo ""
echo "Checking EKS addons..."
aws eks list-addons --cluster-name $CLUSTER_NAME --region $REGION --query "addons" --output text | tr '\t' '\n' | while read addon; do
    STATUS=$(aws eks describe-addon --cluster-name $CLUSTER_NAME --addon-name $addon --region $REGION --query "addon.status" --output text 2>/dev/null)
    if [ "$STATUS" == "ACTIVE" ]; then
        echo -e "${GREEN}✓${NC} $addon: $STATUS"
    else
        echo -e "${YELLOW}⚠${NC} $addon: $STATUS"
    fi
done

# Check GPU node group (should be scaled to zero)
echo ""
echo "Checking GPU node group..."
GPU_NODES=$(kubectl get nodes -l role=gpu --no-headers 2>/dev/null | wc -l)
echo "  GPU nodes: $GPU_NODES (expected: 0 initially)"
if [ "$GPU_NODES" -eq 0 ]; then
    echo -e "${GREEN}✓${NC} GPU nodes scaled to zero (cost saving)"
fi

# Summary
echo ""
echo "=============================================="
echo "Validation Summary"
echo "=============================================="
echo "Cluster: $CLUSTER_NAME"
echo "Region: $REGION"
echo "Nodes: $READY_NODES ready"
echo ""
echo "Next steps:"
echo "1. Install GPU Operator (Prompt 06)"
echo "2. Build and push Docker images (Prompts 07-08)"
echo "3. Deploy LLM application (Prompt 12)"
```

Make it executable and run:

```bash
chmod +x scripts/validate-cluster.sh
./scripts/validate-cluster.sh llm-eks-dev us-east-1
```

---

### Step 9: Document Deployed Resources

Create `docs/deployed-resources.md`:

```markdown
# Deployed AWS Resources

## Deployment Information

- **Date:** [TIMESTAMP]
- **Region:** us-east-1
- **Cluster Name:** llm-eks-dev
- **Terraform State:** infrastructure/terraform/terraform.tfstate

## Resource Inventory

### Networking

| Resource | ID/ARN | Notes |
|----------|--------|-------|
| VPC | [VPC_ID] | 10.0.0.0/16 |
| Public Subnet 1 | [SUBNET_ID] | us-east-1a |
| Public Subnet 2 | [SUBNET_ID] | us-east-1b |
| Private Subnet 1 | [SUBNET_ID] | us-east-1a |
| Private Subnet 2 | [SUBNET_ID] | us-east-1b |
| NAT Gateway | [NAT_ID] | Single for cost |
| Internet Gateway | [IGW_ID] | |

### EKS

| Resource | ID/ARN | Notes |
|----------|--------|-------|
| EKS Cluster | llm-eks-dev | v1.29 |
| System Node Group | llm-eks-dev-system | t3.medium, 1 node |
| GPU Node Group | llm-eks-dev-gpu | g5.xlarge, 0 nodes (Spot) |
| OIDC Provider | [OIDC_ARN] | For IRSA |

### IAM Roles

| Role | Purpose |
|------|---------|
| llm-eks-dev-cluster-role | EKS control plane |
| llm-eks-dev-node-role | EC2 nodes |
| llm-eks-dev-aws-lb-controller-role | ALB Controller |
| llm-eks-dev-external-dns-role | External DNS |
| llm-eks-dev-cluster-autoscaler-role | Cluster Autoscaler |
| llm-eks-dev-ebs-csi-driver-role | EBS CSI Driver |

### Certificates

| Domain | ARN | Status |
|--------|-----|--------|
| llm-api.enjimenez.com | [CERT_ARN] | ISSUED |
| grafana.enjimenez.com | [CERT_ARN] | ISSUED |

### ECR Repositories

| Repository | URL |
|------------|-----|
| llm-eks-dev/llm-server | [ACCOUNT].dkr.ecr.us-east-1.amazonaws.com/llm-eks-dev/llm-server |
| llm-eks-dev/api-gateway | [ACCOUNT].dkr.ecr.us-east-1.amazonaws.com/llm-eks-dev/api-gateway |

## Kubernetes Components

### Helm Releases

| Release | Chart | Namespace | Status |
|---------|-------|-----------|--------|
| aws-load-balancer-controller | eks/aws-load-balancer-controller | kube-system | deployed |
| external-dns | external-dns/external-dns | kube-system | deployed |
| cluster-autoscaler | autoscaler/cluster-autoscaler | kube-system | deployed |
| metrics-server | metrics-server/metrics-server | kube-system | deployed |

### EKS Addons

| Addon | Version | Status |
|-------|---------|--------|
| vpc-cni | [VERSION] | ACTIVE |
| coredns | [VERSION] | ACTIVE |
| kube-proxy | [VERSION] | ACTIVE |
| aws-ebs-csi-driver | [VERSION] | ACTIVE |

## Cost Tracking

### Initial Deployment Costs (per hour)

| Resource | Cost/Hour |
|----------|-----------|
| EKS Control Plane | $0.10 |
| NAT Gateway | $0.045 |
| System Node (t3.medium) | $0.0416 |
| **Total (without GPU)** | **~$0.19** |

### Estimated Daily Cost: ~$4.50 (without GPU)

## Access Information

### kubectl Configuration
```bash
aws eks update-kubeconfig --name llm-eks-dev --region us-east-1
```

### ECR Login
```bash
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin [ACCOUNT].dkr.ecr.us-east-1.amazonaws.com
```
```

Fill in the actual values from terraform outputs.

---

### Step 10: Update Deployment Log

Update `docs/deployment-log.md`:

```markdown
## Prompt 05: Deploy AWS Infrastructure

**Date:** [CURRENT TIMESTAMP]
**Status:** Completed

### Deployment Summary
- **Terraform Apply Duration:** [X minutes]
- **Total Resources Created:** [X]
- **Errors Encountered:** [None/List]

### Key Resources Created

#### EKS Cluster
- Name: llm-eks-dev
- Version: 1.29
- Endpoint: [ENDPOINT_URL]

#### Node Groups
- System: 1 node (t3.medium) - Ready
- GPU: 0 nodes (scaled to zero)

#### Certificates
- llm-api.enjimenez.com: ISSUED
- grafana.enjimenez.com: ISSUED

### Validation Results
```
✓ Cluster accessible
✓ 1 node Ready
✓ CoreDNS running
✓ AWS LB Controller running
✓ External DNS running
✓ Cluster Autoscaler running
✓ Metrics Server running
✓ All EKS addons ACTIVE
✓ GPU nodes scaled to zero
```

### Cost Tracking
- Deployment started: [TIMESTAMP]
- Estimated hourly cost: $0.19

### Notes
[Any issues, observations, or deviations from expected behavior]
```

---

## Validation Checklist

After completing this prompt, verify:

- [ ] Terraform apply completed successfully
- [ ] kubectl can connect to cluster
- [ ] At least 1 node is in Ready state
- [ ] All system pods are Running
- [ ] AWS LB Controller is running
- [ ] External DNS is running
- [ ] Cluster Autoscaler is running
- [ ] Metrics Server is running
- [ ] All EKS addons are ACTIVE
- [ ] ACM certificates are ISSUED
- [ ] ECR login succeeds
- [ ] `scripts/validate-cluster.sh` passes
- [ ] `docs/deployed-resources.md` is created
- [ ] `docs/deployment-log.md` is updated

### Verification Commands

```bash
# Quick validation
kubectl get nodes
kubectl get pods -n kube-system
terraform output eks_cluster_name
terraform output api_domain

# Run validation script
./scripts/validate-cluster.sh
```

---

## Troubleshooting

### Common Issues

**1. Terraform apply fails with IAM error:**
```bash
# Check AWS permissions
aws iam get-user
aws sts get-caller-identity
```

**2. EKS cluster creation timeout:**
- Normal creation takes 10-15 minutes
- Check AWS Console > EKS > Clusters for status

**3. Node group creation fails:**
```bash
# Check EC2 service quotas
aws service-quotas get-service-quota --service-code ec2 --quota-code L-1216C47A
```

**4. Helm releases fail:**
```bash
# Check if nodes are ready
kubectl get nodes
# Check helm status
helm list -A
```

**5. ACM certificate stuck in PENDING_VALIDATION:**
```bash
# Verify Route53 records exist
aws route53 list-resource-record-sets --hosted-zone-id [ZONE_ID]
# Verify domain nameservers
dig NS enjimenez.com
```

---

## Deliverables

| File | Purpose | Status |
|------|---------|--------|
| Terraform state | Infrastructure state | Created (local) |
| `docs/terraform-outputs.json` | Output values | Created |
| `scripts/validate-cluster.sh` | Cluster validation | Created |
| `docs/deployed-resources.md` | Resource inventory | Created |
| `docs/deployment-log.md` | Deployment log | Updated |

---

## Cost Alert

**Resources are now incurring costs!**

Current estimated costs:
- ~$0.19/hour ($4.56/day) minimum
- No GPU costs yet (scaled to zero)

To minimize costs:
1. Do not leave GPU pods running unnecessarily
2. Complete testing promptly
3. Run cleanup (Prompt 24) when done

---

## Next Steps

Proceed to **Prompt 06: Install GPU Operator and Cluster Components**

The next prompt will:
1. Install NVIDIA GPU Operator
2. Configure DCGM exporter for metrics
3. Verify GPU scheduling capability
4. Create necessary namespaces
