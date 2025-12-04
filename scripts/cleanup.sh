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
echo "  - Route53 records (llm-api.*, grafana.* only)"
echo "  - ACM certificates"
echo "  - IAM roles and policies"
echo ""
echo -e "${GREEN}Resources PRESERVED (not deleted):${NC}"
echo "  - Route53 hosted zone (your domain)"
echo "  - Other Route53 DNS records not related to this project"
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
