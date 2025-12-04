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
