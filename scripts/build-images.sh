#!/bin/bash
# =============================================================================
# Docker Image Build Script
# =============================================================================
# Builds and optionally scans Docker images for the LLM project
# =============================================================================

set -e

# Configuration
PROJECT_NAME="${PROJECT_NAME:-llm-eks}"
VERSION="${VERSION:-latest}"
SCAN_IMAGES="${SCAN_IMAGES:-true}"
PUSH_IMAGES="${PUSH_IMAGES:-false}"
ECR_REGISTRY="${ECR_REGISTRY:-}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "=============================================="
echo "Docker Image Build Script"
echo "=============================================="
echo ""
echo "Project: $PROJECT_NAME"
echo "Version: $VERSION"
echo "Scan: $SCAN_IMAGES"
echo "Push: $PUSH_IMAGES"
echo ""

# Function to build image
build_image() {
    local name=$1
    local path=$2
    local tag="${PROJECT_NAME}/${name}:${VERSION}"

    echo -e "${YELLOW}Building ${tag}...${NC}"

    docker build -t "$tag" "$path"

    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ Built ${tag}${NC}"
    else
        echo -e "${RED}✗ Failed to build ${tag}${NC}"
        exit 1
    fi
}

# Function to scan image
scan_image() {
    local name=$1
    local tag="${PROJECT_NAME}/${name}:${VERSION}"

    if ! command -v trivy &> /dev/null; then
        echo -e "${YELLOW}Trivy not installed, skipping scan${NC}"
        return 0
    fi

    echo -e "${YELLOW}Scanning ${tag}...${NC}"

    trivy image --ignorefile docker/.trivyignore --severity HIGH,CRITICAL "$tag"

    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ Scan completed for ${tag}${NC}"
    else
        echo -e "${YELLOW}⚠ Vulnerabilities found in ${tag}${NC}"
    fi
}

# Function to tag for ECR
tag_for_ecr() {
    local name=$1
    local local_tag="${PROJECT_NAME}/${name}:${VERSION}"
    local ecr_tag="${ECR_REGISTRY}/${PROJECT_NAME}/${name}:${VERSION}"

    echo -e "${YELLOW}Tagging ${local_tag} -> ${ecr_tag}${NC}"
    docker tag "$local_tag" "$ecr_tag"
}

# Build LLM Server
echo ""
echo "=== Building LLM Server ==="
build_image "llm-server" "docker/llm-server"

# Build API Gateway
echo ""
echo "=== Building API Gateway ==="
build_image "api-gateway" "docker/api-gateway"

# Scan images
if [ "$SCAN_IMAGES" = "true" ]; then
    echo ""
    echo "=== Scanning Images ==="
    scan_image "llm-server"
    scan_image "api-gateway"
fi

# Tag for ECR
if [ -n "$ECR_REGISTRY" ]; then
    echo ""
    echo "=== Tagging for ECR ==="
    tag_for_ecr "llm-server"
    tag_for_ecr "api-gateway"
fi

# List built images
echo ""
echo "=== Built Images ==="
docker images | grep "$PROJECT_NAME"

echo ""
echo -e "${GREEN}Build completed successfully!${NC}"

if [ "$PUSH_IMAGES" = "true" ] && [ -n "$ECR_REGISTRY" ]; then
    echo ""
    echo "To push images to ECR, run:"
    echo "  ./scripts/push-images.sh"
fi
