# Prompt 23: Prepare Cleanup Scripts

## Context

Final report is complete. Now we prepare scripts to destroy all resources.

**Previous Work:** Final report (Prompt 22)

## Objectives

1. Create comprehensive cleanup script
2. Create verification script
3. Document cleanup checklist
4. Ensure no orphaned resources

## Actions

### Step 1: Create Cleanup Script

Create `scripts/cleanup.sh`:

```bash
#!/bin/bash
# =============================================================================
# AWS Resource Cleanup Script
# =============================================================================
# Destroys all resources created for the LLM EKS project
# DANGER: This will permanently delete all resources!
# =============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${RED}"
echo "=============================================="
echo "        AWS RESOURCE CLEANUP SCRIPT          "
echo "=============================================="
echo -e "${NC}"
echo ""
echo -e "${YELLOW}WARNING: This will PERMANENTLY DELETE all project resources!${NC}"
echo ""
echo "Resources to be deleted:"
echo "  - Helm releases"
echo "  - Kubernetes namespaces"
echo "  - EKS cluster and node groups"
echo "  - VPC, subnets, NAT gateway"
echo "  - ECR repositories and images"
echo "  - Route53 records"
echo "  - ACM certificates"
echo "  - IAM roles and policies"
echo ""
read -p "Type 'DELETE ALL' to confirm: " CONFIRM

if [ "$CONFIRM" != "DELETE ALL" ]; then
    echo "Aborted."
    exit 1
fi

echo ""
echo "Starting cleanup..."
echo ""

# Step 1: Delete Helm releases
echo "=== Step 1: Deleting Helm releases ==="
helm uninstall llm-api -n llm-serving 2>/dev/null || echo "  llm-api not found or already deleted"
helm uninstall prometheus -n monitoring 2>/dev/null || echo "  prometheus not found or already deleted"
helm uninstall gpu-operator -n gpu-operator 2>/dev/null || echo "  gpu-operator not found or already deleted"
echo -e "${GREEN}✓ Helm releases deleted${NC}"

# Step 2: Delete Kubernetes namespaces
echo ""
echo "=== Step 2: Deleting Kubernetes namespaces ==="
kubectl delete namespace llm-serving --timeout=60s 2>/dev/null || echo "  llm-serving not found"
kubectl delete namespace monitoring --timeout=60s 2>/dev/null || echo "  monitoring not found"
kubectl delete namespace gpu-operator --timeout=60s 2>/dev/null || echo "  gpu-operator not found"
echo -e "${GREEN}✓ Namespaces deleted${NC}"

# Step 3: Wait for load balancers to be deleted
echo ""
echo "=== Step 3: Waiting for ALB cleanup ==="
echo "  Waiting 90 seconds for load balancers to be deleted..."
sleep 90
echo -e "${GREEN}✓ ALB cleanup wait complete${NC}"

# Step 4: Delete cluster autoscaler, external-dns, etc.
echo ""
echo "=== Step 4: Deleting cluster components ==="
helm uninstall aws-load-balancer-controller -n kube-system 2>/dev/null || true
helm uninstall external-dns -n kube-system 2>/dev/null || true
helm uninstall cluster-autoscaler -n kube-system 2>/dev/null || true
helm uninstall metrics-server -n kube-system 2>/dev/null || true
echo -e "${GREEN}✓ Cluster components deleted${NC}"

# Step 5: Terraform destroy
echo ""
echo "=== Step 5: Terraform destroy ==="
cd infrastructure/terraform

# First, remove helm releases from state to avoid dependency issues
terraform state rm helm_release.aws_load_balancer_controller 2>/dev/null || true
terraform state rm helm_release.external_dns 2>/dev/null || true
terraform state rm helm_release.cluster_autoscaler 2>/dev/null || true
terraform state rm helm_release.metrics_server 2>/dev/null || true

# Destroy all resources
terraform destroy -auto-approve

cd ../..
echo -e "${GREEN}✓ Terraform resources destroyed${NC}"

# Step 6: Clean up any remaining resources
echo ""
echo "=== Step 6: Final cleanup ==="

# Delete orphaned security groups
echo "  Checking for orphaned security groups..."
aws ec2 describe-security-groups \
    --filters "Name=tag:Project,Values=llm-eks" \
    --query 'SecurityGroups[].GroupId' \
    --output text | while read sg; do
    if [ -n "$sg" ]; then
        echo "  Deleting security group: $sg"
        aws ec2 delete-security-group --group-id "$sg" 2>/dev/null || true
    fi
done

# Delete orphaned network interfaces
echo "  Checking for orphaned network interfaces..."
aws ec2 describe-network-interfaces \
    --filters "Name=tag:Project,Values=llm-eks" \
    --query 'NetworkInterfaces[].NetworkInterfaceId' \
    --output text | while read eni; do
    if [ -n "$eni" ]; then
        echo "  Deleting network interface: $eni"
        aws ec2 delete-network-interface --network-interface-id "$eni" 2>/dev/null || true
    fi
done

echo -e "${GREEN}✓ Final cleanup complete${NC}"

echo ""
echo -e "${GREEN}=============================================="
echo "           CLEANUP COMPLETE!                 "
echo "=============================================="
echo -e "${NC}"
echo ""
echo "Run ./scripts/verify-cleanup.sh to verify all resources are deleted."
```

### Step 2: Create Verification Script

Create `scripts/verify-cleanup.sh`:

```bash
#!/bin/bash
# =============================================================================
# Cleanup Verification Script
# =============================================================================
# Verifies all AWS resources have been deleted
# =============================================================================

echo "=============================================="
echo "       Cleanup Verification                   "
echo "=============================================="
echo ""

ERRORS=0

check_empty() {
    local name=$1
    local result=$2
    if [ -n "$result" ] && [ "$result" != "None" ] && [ "$result" != "[]" ]; then
        echo "✗ $name: FOUND - $result"
        ((ERRORS++))
    else
        echo "✓ $name: Clean"
    fi
}

echo "=== Checking EKS ==="
EKS=$(aws eks list-clusters --query "clusters[?contains(@, 'llm-eks')]" --output text 2>/dev/null)
check_empty "EKS Clusters" "$EKS"

echo ""
echo "=== Checking VPC ==="
VPC=$(aws ec2 describe-vpcs --filters "Name=tag:Project,Values=llm-eks" --query 'Vpcs[].VpcId' --output text 2>/dev/null)
check_empty "VPCs" "$VPC"

echo ""
echo "=== Checking NAT Gateways ==="
NAT=$(aws ec2 describe-nat-gateways --filter "Name=tag:Project,Values=llm-eks" --query 'NatGateways[?State!=`deleted`].NatGatewayId' --output text 2>/dev/null)
check_empty "NAT Gateways" "$NAT"

echo ""
echo "=== Checking Load Balancers ==="
ALB=$(aws elbv2 describe-load-balancers --query "LoadBalancers[?contains(LoadBalancerName, 'llm')].LoadBalancerArn" --output text 2>/dev/null)
check_empty "Load Balancers" "$ALB"

echo ""
echo "=== Checking EC2 Instances ==="
EC2=$(aws ec2 describe-instances --filters "Name=tag:Project,Values=llm-eks" "Name=instance-state-name,Values=running,pending,stopping,stopped" --query 'Reservations[].Instances[].InstanceId' --output text 2>/dev/null)
check_empty "EC2 Instances" "$EC2"

echo ""
echo "=== Checking ECR Repositories ==="
ECR=$(aws ecr describe-repositories --query "repositories[?contains(repositoryName, 'llm-eks')].repositoryName" --output text 2>/dev/null)
check_empty "ECR Repositories" "$ECR"

echo ""
echo "=== Checking Route53 Records ==="
# Check for project-specific records
echo "  (Manual check required for Route53 records)"

echo ""
echo "=============================================="
if [ $ERRORS -eq 0 ]; then
    echo "✓ All resources cleaned up successfully!"
else
    echo "✗ $ERRORS resource(s) still found. Manual cleanup may be required."
fi
echo "=============================================="
```

### Step 3: Create Cleanup Checklist

Create `docs/cleanup-checklist.md`:

```markdown
# Cleanup Checklist

## Before Cleanup

- [ ] Export any data you want to keep
- [ ] Take screenshots of Grafana dashboards
- [ ] Save load test results
- [ ] Note final costs in deployment log

## Cleanup Steps

Run `./scripts/cleanup.sh` which performs:

- [ ] Delete Helm releases (llm-api, prometheus, gpu-operator)
- [ ] Delete Kubernetes namespaces
- [ ] Wait for ALB deletion
- [ ] Delete cluster components
- [ ] Run terraform destroy

## Verification

Run `./scripts/verify-cleanup.sh` to check:

- [ ] No EKS clusters remaining
- [ ] No VPCs remaining
- [ ] No NAT gateways remaining
- [ ] No load balancers remaining
- [ ] No EC2 instances remaining
- [ ] No ECR repositories remaining

## Manual Checks

- [ ] AWS Console > EKS - No clusters
- [ ] AWS Console > VPC - No project VPCs
- [ ] AWS Console > EC2 - No instances
- [ ] AWS Console > Cost Explorer - No ongoing charges

## Post-Cleanup

- [ ] Update deployment log with final cost
- [ ] Archive project documentation
- [ ] Remove kubectl context: `kubectl config delete-context <context-name>`
```

Make scripts executable:
```bash
chmod +x scripts/cleanup.sh
chmod +x scripts/verify-cleanup.sh
```

---

## Validation Checklist

- [ ] `scripts/cleanup.sh` created
- [ ] `scripts/verify-cleanup.sh` created
- [ ] `docs/cleanup-checklist.md` created
- [ ] Scripts are executable

---

## Next Steps

Proceed to **Prompt 24: Execute Cleanup** (when ready to destroy resources)
