#!/bin/bash
# =============================================================================
# Docker Image Push Script
# =============================================================================
# Pushes Docker images to AWS ECR
# =============================================================================

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "=============================================="
echo "Docker Image Push Script"
echo "=============================================="
echo ""

# Load environment variables
if [ -f ".env.ecr" ]; then
    source .env.ecr
else
    echo -e "${RED}Error: .env.ecr not found. Run the ECR setup first.${NC}"
    exit 1
fi

# Configuration
VERSION="${VERSION:-latest}"
LOCAL_PROJECT="llm-eks"

echo "AWS Region: $AWS_REGION"
echo "ECR Registry: $ECR_REGISTRY"
echo "Version: $VERSION"
echo ""

# Function to push image
push_image() {
    local local_name=$1
    local ecr_repo=$2
    local local_tag="${LOCAL_PROJECT}/${local_name}:${VERSION}"
    local ecr_tag="${ecr_repo}:${VERSION}"

    echo -e "${YELLOW}Processing ${local_name}...${NC}"

    # Check if local image exists
    if ! docker image inspect "$local_tag" &> /dev/null; then
        echo -e "${RED}Error: Local image ${local_tag} not found${NC}"
        echo "Run ./scripts/build-images.sh first"
        return 1
    fi

    # Tag for ECR
    echo "  Tagging: $local_tag -> $ecr_tag"
    docker tag "$local_tag" "$ecr_tag"

    # Push to ECR
    echo "  Pushing to ECR..."
    docker push "$ecr_tag"

    if [ $? -eq 0 ]; then
        echo -e "${GREEN}  ✓ Successfully pushed ${ecr_tag}${NC}"
    else
        echo -e "${RED}  ✗ Failed to push ${ecr_tag}${NC}"
        return 1
    fi

    # Also tag and push as 'latest' if VERSION is not 'latest'
    if [ "$VERSION" != "latest" ]; then
        local ecr_latest="${ecr_repo}:latest"
        docker tag "$local_tag" "$ecr_latest"
        docker push "$ecr_latest"
        echo -e "${GREEN}  ✓ Also pushed as latest${NC}"
    fi
}

# Authenticate to ECR
echo "=== Authenticating to ECR ==="
aws ecr get-login-password --region $AWS_REGION | \
    docker login --username AWS --password-stdin $ECR_REGISTRY

if [ $? -ne 0 ]; then
    echo -e "${RED}Failed to authenticate to ECR${NC}"
    exit 1
fi
echo -e "${GREEN}✓ ECR authentication successful${NC}"
echo ""

# Push LLM Server
echo "=== Pushing LLM Server ==="
push_image "llm-server" "$LLM_SERVER_REPO"
echo ""

# Push API Gateway
echo "=== Pushing API Gateway ==="
push_image "api-gateway" "$API_GATEWAY_REPO"
echo ""

# Verify images in ECR
echo "=== Verifying Images in ECR ==="

echo "LLM Server images:"
aws ecr describe-images --repository-name llm-eks-dev/llm-server --region $AWS_REGION \
    --query 'imageDetails[*].[imageTags,imagePushedAt]' --output table 2>/dev/null || \
    echo "  Could not list images (repository may have different name)"

echo ""
echo "API Gateway images:"
aws ecr describe-images --repository-name llm-eks-dev/api-gateway --region $AWS_REGION \
    --query 'imageDetails[*].[imageTags,imagePushedAt]' --output table 2>/dev/null || \
    echo "  Could not list images (repository may have different name)"

echo ""
echo "=============================================="
echo -e "${GREEN}All images pushed successfully!${NC}"
echo "=============================================="
echo ""
echo "Image URLs:"
echo "  LLM Server:  ${LLM_SERVER_REPO}:${VERSION}"
echo "  API Gateway: ${API_GATEWAY_REPO}:${VERSION}"
