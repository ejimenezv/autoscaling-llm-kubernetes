#!/bin/bash
# =============================================================================
# EKS Cluster Validation Script
# =============================================================================
# Validates the LLM Autoscaling EKS infrastructure deployment
# =============================================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
CLUSTER_NAME="${CLUSTER_NAME:-llm-eks-dev}"
AWS_REGION="${AWS_REGION:-us-east-1}"

echo "=============================================="
echo "EKS Cluster Validation Script"
echo "=============================================="
echo "Cluster: $CLUSTER_NAME"
echo "Region: $AWS_REGION"
echo "=============================================="

# Function to check command result
check_result() {
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ $1${NC}"
        return 0
    else
        echo -e "${RED}✗ $1${NC}"
        return 1
    fi
}

# Function to print section header
section() {
    echo ""
    echo -e "${YELLOW}>>> $1${NC}"
    echo "----------------------------------------------"
}

ERRORS=0

# =============================================================================
# 1. Check AWS CLI Configuration
# =============================================================================
section "Checking AWS CLI Configuration"

aws sts get-caller-identity > /dev/null 2>&1
check_result "AWS CLI configured and authenticated" || ((ERRORS++))

# =============================================================================
# 2. Check EKS Cluster Status
# =============================================================================
section "Checking EKS Cluster Status"

CLUSTER_STATUS=$(aws eks describe-cluster --name $CLUSTER_NAME --region $AWS_REGION --query 'cluster.status' --output text 2>/dev/null)
if [ "$CLUSTER_STATUS" == "ACTIVE" ]; then
    echo -e "${GREEN}✓ EKS cluster is ACTIVE${NC}"
else
    echo -e "${RED}✗ EKS cluster status: $CLUSTER_STATUS${NC}"
    ((ERRORS++))
fi

# =============================================================================
# 3. Check kubectl Configuration
# =============================================================================
section "Checking kubectl Configuration"

kubectl cluster-info > /dev/null 2>&1
check_result "kubectl connected to cluster" || ((ERRORS++))

# =============================================================================
# 4. Check Node Groups
# =============================================================================
section "Checking Node Groups"

echo "Node status:"
kubectl get nodes -o wide

READY_NODES=$(kubectl get nodes --no-headers | grep -c "Ready" || echo "0")
if [ "$READY_NODES" -ge 1 ]; then
    echo -e "${GREEN}✓ $READY_NODES node(s) in Ready state${NC}"
else
    echo -e "${RED}✗ No nodes in Ready state${NC}"
    ((ERRORS++))
fi

# =============================================================================
# 5. Check System Pods
# =============================================================================
section "Checking System Pods (kube-system)"

kubectl get pods -n kube-system

# Check critical components
COMPONENTS=("coredns" "aws-node" "kube-proxy" "aws-load-balancer-controller" "cluster-autoscaler" "external-dns" "ebs-csi" "metrics-server")

for component in "${COMPONENTS[@]}"; do
    RUNNING=$(kubectl get pods -n kube-system 2>/dev/null | grep "$component" | grep -c "Running" || echo "0")
    if [ "$RUNNING" -ge 1 ]; then
        echo -e "${GREEN}✓ $component is running ($RUNNING instance(s))${NC}"
    else
        echo -e "${RED}✗ $component is not running${NC}"
        ((ERRORS++))
    fi
done

# =============================================================================
# 6. Check ECR Repositories
# =============================================================================
section "Checking ECR Repositories"

LLM_SERVER_REPO=$(aws ecr describe-repositories --region $AWS_REGION --query "repositories[?contains(repositoryName, 'llm-server')].repositoryName" --output text 2>/dev/null)
API_GATEWAY_REPO=$(aws ecr describe-repositories --region $AWS_REGION --query "repositories[?contains(repositoryName, 'api-gateway')].repositoryName" --output text 2>/dev/null)

if [ -n "$LLM_SERVER_REPO" ]; then
    echo -e "${GREEN}✓ LLM Server repository exists: $LLM_SERVER_REPO${NC}"
else
    echo -e "${RED}✗ LLM Server repository not found${NC}"
    ((ERRORS++))
fi

if [ -n "$API_GATEWAY_REPO" ]; then
    echo -e "${GREEN}✓ API Gateway repository exists: $API_GATEWAY_REPO${NC}"
else
    echo -e "${RED}✗ API Gateway repository not found${NC}"
    ((ERRORS++))
fi

# =============================================================================
# 7. Check ACM Certificates
# =============================================================================
section "Checking ACM Certificates"

aws acm list-certificates --region $AWS_REGION --query 'CertificateSummaryList[?contains(DomainName, `enjimenez.com`)].{Domain:DomainName,Status:Status}' --output table

ISSUED_CERTS=$(aws acm list-certificates --region $AWS_REGION --query 'CertificateSummaryList[?Status==`ISSUED`]' --output text | wc -l)
if [ "$ISSUED_CERTS" -ge 1 ]; then
    echo -e "${GREEN}✓ At least 1 ACM certificate is ISSUED${NC}"
else
    echo -e "${YELLOW}! No ACM certificates in ISSUED state yet (may take a few minutes)${NC}"
fi

# =============================================================================
# 8. Check VPC and Networking
# =============================================================================
section "Checking VPC and Networking"

VPC_ID=$(aws eks describe-cluster --name $CLUSTER_NAME --region $AWS_REGION --query 'cluster.resourcesVpcConfig.vpcId' --output text 2>/dev/null)
if [ -n "$VPC_ID" ]; then
    echo -e "${GREEN}✓ VPC exists: $VPC_ID${NC}"
else
    echo -e "${RED}✗ VPC not found${NC}"
    ((ERRORS++))
fi

# =============================================================================
# 9. Check OIDC Provider
# =============================================================================
section "Checking OIDC Provider"

OIDC_ISSUER=$(aws eks describe-cluster --name $CLUSTER_NAME --region $AWS_REGION --query 'cluster.identity.oidc.issuer' --output text 2>/dev/null)
if [ -n "$OIDC_ISSUER" ]; then
    echo -e "${GREEN}✓ OIDC provider configured: $OIDC_ISSUER${NC}"
else
    echo -e "${RED}✗ OIDC provider not configured${NC}"
    ((ERRORS++))
fi

# =============================================================================
# Summary
# =============================================================================
echo ""
echo "=============================================="
echo "Validation Summary"
echo "=============================================="

if [ $ERRORS -eq 0 ]; then
    echo -e "${GREEN}All validations passed! Cluster is ready for deployment.${NC}"
    exit 0
else
    echo -e "${RED}$ERRORS validation(s) failed. Please review the errors above.${NC}"
    exit 1
fi
