#!/bin/bash

# =============================================================================
# LLM Autoscaling EKS Project - Setup Validation Script
# =============================================================================
# This script validates that all required tools are installed and configured
# =============================================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "=============================================="
echo "LLM Autoscaling EKS - Environment Validation"
echo "=============================================="
echo ""

# Track validation status
ERRORS=0

# Function to check if command exists
check_command() {
    local cmd=$1
    local min_version=$2
    local install_hint=$3

    if command -v "$cmd" &> /dev/null; then
        local version=$($cmd --version 2>&1 | head -1)
        echo -e "${GREEN}✓${NC} $cmd is installed: $version"
        return 0
    else
        echo -e "${RED}✗${NC} $cmd is NOT installed"
        echo -e "  ${YELLOW}Install hint:${NC} $install_hint"
        ((ERRORS++))
        return 1
    fi
}

# Function to check AWS configuration
check_aws_config() {
    echo ""
    echo "Checking AWS Configuration..."
    echo "-----------------------------"

    if aws sts get-caller-identity &> /dev/null; then
        local account=$(aws sts get-caller-identity --query Account --output text)
        local arn=$(aws sts get-caller-identity --query Arn --output text)
        echo -e "${GREEN}✓${NC} AWS CLI is configured"
        echo "  Account: $account"
        echo "  ARN: $arn"

        # Check default region
        local region=$(aws configure get region 2>/dev/null || echo "not set")
        if [ "$region" == "not set" ]; then
            echo -e "${YELLOW}⚠${NC} Default region not set. Will need to specify region explicitly."
        else
            echo "  Region: $region"
        fi
    else
        echo -e "${RED}✗${NC} AWS CLI is not configured or credentials are invalid"
        echo ""
        echo -e "  ${YELLOW}To configure AWS CLI:${NC}"
        echo "  1. Go to AWS Console → IAM → Users → Your User → Security Credentials"
        echo "  2. Create Access Key (select 'Command Line Interface')"
        echo "  3. Run: aws configure"
        echo "     - Enter your Access Key ID"
        echo "     - Enter your Secret Access Key"
        echo "     - Default region: us-east-1"
        echo "     - Default output: json"
        echo ""
        ((ERRORS++))
    fi
}

# Check required tools
echo "Checking Required Tools..."
echo "--------------------------"

check_command "aws" "2.0" "https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html"
check_command "terraform" "1.5" "https://developer.hashicorp.com/terraform/downloads"
check_command "kubectl" "1.28" "https://kubernetes.io/docs/tasks/tools/"
check_command "helm" "3.0" "https://helm.sh/docs/intro/install/"
check_command "docker" "20.0" "https://docs.docker.com/get-docker/"
check_command "git" "2.0" "https://git-scm.com/downloads"

# Check optional tools
echo ""
echo "Checking Optional Tools..."
echo "--------------------------"
check_command "jq" "" "https://stedolan.github.io/jq/download/" || true
check_command "yq" "" "https://github.com/mikefarah/yq#install" || true

# Check AWS configuration
check_aws_config

# Check Docker daemon
echo ""
echo "Checking Docker Daemon..."
echo "-------------------------"
if docker info &> /dev/null; then
    echo -e "${GREEN}✓${NC} Docker daemon is running"
else
    echo -e "${YELLOW}⚠${NC} Docker daemon is not running (required for building images)"
fi

# Check project structure
echo ""
echo "Checking Project Structure..."
echo "-----------------------------"
REQUIRED_DIRS=(
    "docs"
    "infrastructure/terraform"
    "docker/llm-server"
    "docker/api-gateway"
    "kubernetes/base"
    "kubernetes/llm"
    "helm/llm-api"
    "scripts"
)

for dir in "${REQUIRED_DIRS[@]}"; do
    if [ -d "$dir" ]; then
        echo -e "${GREEN}✓${NC} Directory exists: $dir"
    else
        echo -e "${RED}✗${NC} Missing directory: $dir"
        ((ERRORS++))
    fi
done

# Summary
echo ""
echo "=============================================="
echo "Validation Summary"
echo "=============================================="

if [ $ERRORS -eq 0 ]; then
    echo -e "${GREEN}All checks passed!${NC} You are ready to proceed."
    echo ""
    echo "Next steps:"
    echo "1. Review docs/01-case-definition.md"
    echo "2. Review docs/02-model-selection.md"
    echo "3. Proceed to Prompt 02: Terraform VPC Configuration"
else
    echo -e "${RED}$ERRORS error(s) found.${NC} Please fix the issues above before proceeding."
    exit 1
fi

echo ""
echo "Environment Information:"
echo "------------------------"
echo "Date: $(date)"
echo "Working Directory: $(pwd)"
echo "User: $(whoami)"
if command -v terraform &> /dev/null; then
    echo "Terraform Version: $(terraform version | head -1)"
fi
if command -v kubectl &> /dev/null; then
    echo "Kubectl Version: $(kubectl version --client --short 2>/dev/null || kubectl version --client | head -1)"
fi
