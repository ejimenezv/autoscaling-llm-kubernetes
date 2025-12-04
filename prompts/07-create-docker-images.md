# Prompt 07: Create Docker Images for LLM Server and Gateway

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. The cluster is deployed with GPU Operator ready.

**Previous Work Completed:**
- Prompts 01-05: Infrastructure deployed
- Prompt 06: GPU Operator and cluster components installed

**Files to Reference:**
- `docs/02-model-selection.md` - vLLM and Mistral 7B configuration
- `docs/03-llm-patterns.md` - Continuous batching pattern

## Objectives

1. Create Dockerfile for vLLM server (LLM inference)
2. Create Dockerfile for API Gateway (FastAPI)
3. Create FastAPI application with OpenAI-compatible endpoints
4. Implement health checks and metrics endpoints
5. Configure security scanning with Trivy

## Prerequisites

- Docker installed and running
- Prompt 06 completed successfully

## Actions

### Step 1: Create vLLM Server Dockerfile

Create `docker/llm-server/Dockerfile`:

```dockerfile
# =============================================================================
# vLLM Server Dockerfile
# =============================================================================
# Multi-stage build for vLLM with Mistral 7B support
# Optimized for NVIDIA A10G (24GB VRAM)
# =============================================================================

# -----------------------------------------------------------------------------
# Build stage - Install dependencies
# -----------------------------------------------------------------------------
FROM vllm/vllm-openai:v0.4.0 AS base

# Set environment variables
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# Install additional utilities
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    && rm -rf /var/lib/apt/lists/*

# -----------------------------------------------------------------------------
# Production stage
# -----------------------------------------------------------------------------
FROM base AS production

# Create non-root user for security
RUN groupadd -r vllm && useradd -r -g vllm vllm

# Set working directory
WORKDIR /app

# Copy entrypoint script
COPY entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/entrypoint.sh

# Create directory for model cache
RUN mkdir -p /app/models && chown -R vllm:vllm /app

# Environment variables for vLLM
ENV MODEL_NAME="mistralai/Mistral-7B-Instruct-v0.2" \
    QUANTIZATION="bitsandbytes" \
    MAX_MODEL_LEN="4096" \
    GPU_MEMORY_UTILIZATION="0.9" \
    MAX_NUM_BATCHED_TOKENS="8192" \
    MAX_NUM_SEQS="64" \
    PORT="8000" \
    HOST="0.0.0.0" \
    TRUST_REMOTE_CODE="true"

# Expose port
EXPOSE 8000

# Health check
HEALTHCHECK --interval=30s --timeout=30s --start-period=120s --retries=3 \
    CMD curl -f http://localhost:8000/health || exit 1

# Switch to non-root user
USER vllm

# Entrypoint
ENTRYPOINT ["/app/entrypoint.sh"]
```

Create `docker/llm-server/entrypoint.sh`:

```bash
#!/bin/bash
# =============================================================================
# vLLM Server Entrypoint
# =============================================================================

set -e

echo "Starting vLLM server..."
echo "Model: $MODEL_NAME"
echo "Quantization: $QUANTIZATION"
echo "Max Model Length: $MAX_MODEL_LEN"
echo "GPU Memory Utilization: $GPU_MEMORY_UTILIZATION"

# Build command arguments
ARGS=(
    "--model" "$MODEL_NAME"
    "--max-model-len" "$MAX_MODEL_LEN"
    "--gpu-memory-utilization" "$GPU_MEMORY_UTILIZATION"
    "--max-num-batched-tokens" "$MAX_NUM_BATCHED_TOKENS"
    "--max-num-seqs" "$MAX_NUM_SEQS"
    "--port" "$PORT"
    "--host" "$HOST"
)

# Add quantization if specified
if [ -n "$QUANTIZATION" ] && [ "$QUANTIZATION" != "none" ]; then
    ARGS+=("--quantization" "$QUANTIZATION")
fi

# Add trust remote code if enabled
if [ "$TRUST_REMOTE_CODE" = "true" ]; then
    ARGS+=("--trust-remote-code")
fi

# Add HuggingFace token if provided
if [ -n "$HF_TOKEN" ]; then
    export HUGGING_FACE_HUB_TOKEN="$HF_TOKEN"
fi

# Execute vLLM server
exec python -m vllm.entrypoints.openai.api_server "${ARGS[@]}"
```

Make entrypoint executable:
```bash
chmod +x docker/llm-server/entrypoint.sh
```

---

### Step 2: Create API Gateway Application

Create `docker/api-gateway/app/main.py`:

```python
"""
API Gateway for LLM Service
============================
FastAPI application providing OpenAI-compatible API endpoints
with rate limiting, metrics, and health checks.
"""

import os
import time
import asyncio
from typing import Optional, List, Dict, Any
from contextlib import asynccontextmanager

import httpx
from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse, JSONResponse
from pydantic import BaseModel, Field
from prometheus_client import Counter, Histogram, generate_latest, CONTENT_TYPE_LATEST
import logging

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Environment variables
VLLM_HOST = os.getenv("VLLM_HOST", "vllm-server")
VLLM_PORT = os.getenv("VLLM_PORT", "8000")
VLLM_URL = f"http://{VLLM_HOST}:{VLLM_PORT}"
MAX_RETRIES = int(os.getenv("MAX_RETRIES", "3"))
TIMEOUT = float(os.getenv("TIMEOUT", "120.0"))

# Prometheus metrics
REQUEST_COUNT = Counter(
    "api_requests_total",
    "Total API requests",
    ["method", "endpoint", "status"]
)
REQUEST_LATENCY = Histogram(
    "api_request_latency_seconds",
    "Request latency in seconds",
    ["method", "endpoint"],
    buckets=[0.1, 0.25, 0.5, 1.0, 2.5, 5.0, 10.0, 30.0, 60.0, 120.0]
)
TOKENS_GENERATED = Counter(
    "tokens_generated_total",
    "Total tokens generated"
)
ACTIVE_REQUESTS = Counter(
    "active_requests",
    "Currently active requests"
)


# Pydantic models
class Message(BaseModel):
    role: str
    content: str


class ChatCompletionRequest(BaseModel):
    model: str
    messages: List[Message]
    max_tokens: Optional[int] = 256
    temperature: Optional[float] = 0.7
    top_p: Optional[float] = 1.0
    stream: Optional[bool] = False
    stop: Optional[List[str]] = None


class CompletionRequest(BaseModel):
    model: str
    prompt: str
    max_tokens: Optional[int] = 256
    temperature: Optional[float] = 0.7
    top_p: Optional[float] = 1.0
    stream: Optional[bool] = False
    stop: Optional[List[str]] = None


class HealthResponse(BaseModel):
    status: str
    vllm_status: str
    timestamp: float


# HTTP client
http_client: Optional[httpx.AsyncClient] = None


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Manage application lifespan."""
    global http_client
    http_client = httpx.AsyncClient(timeout=TIMEOUT)
    logger.info(f"API Gateway started. vLLM backend: {VLLM_URL}")
    yield
    await http_client.aclose()
    logger.info("API Gateway shutdown")


# FastAPI app
app = FastAPI(
    title="LLM API Gateway",
    description="OpenAI-compatible API Gateway for LLM inference",
    version="1.0.0",
    lifespan=lifespan
)

# CORS middleware
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def metrics_middleware(request: Request, call_next):
    """Middleware to track request metrics."""
    start_time = time.time()
    response = await call_next(request)
    duration = time.time() - start_time

    REQUEST_COUNT.labels(
        method=request.method,
        endpoint=request.url.path,
        status=response.status_code
    ).inc()

    REQUEST_LATENCY.labels(
        method=request.method,
        endpoint=request.url.path
    ).observe(duration)

    return response


@app.get("/health", response_model=HealthResponse)
async def health_check():
    """Health check endpoint."""
    vllm_status = "unknown"

    try:
        response = await http_client.get(f"{VLLM_URL}/health", timeout=5.0)
        vllm_status = "healthy" if response.status_code == 200 else "unhealthy"
    except Exception as e:
        logger.warning(f"vLLM health check failed: {e}")
        vllm_status = "unreachable"

    return HealthResponse(
        status="healthy",
        vllm_status=vllm_status,
        timestamp=time.time()
    )


@app.get("/ready")
async def readiness_check():
    """Readiness probe for Kubernetes."""
    try:
        response = await http_client.get(f"{VLLM_URL}/health", timeout=5.0)
        if response.status_code == 200:
            return {"status": "ready"}
        raise HTTPException(status_code=503, detail="vLLM not ready")
    except httpx.RequestError:
        raise HTTPException(status_code=503, detail="vLLM unreachable")


@app.get("/metrics")
async def metrics():
    """Prometheus metrics endpoint."""
    return Response(
        content=generate_latest(),
        media_type=CONTENT_TYPE_LATEST
    )


@app.post("/v1/chat/completions")
async def chat_completions(request: ChatCompletionRequest):
    """OpenAI-compatible chat completions endpoint."""
    logger.info(f"Chat completion request: model={request.model}, stream={request.stream}")

    try:
        payload = request.model_dump()

        if request.stream:
            return StreamingResponse(
                stream_chat_response(payload),
                media_type="text/event-stream"
            )

        response = await http_client.post(
            f"{VLLM_URL}/v1/chat/completions",
            json=payload,
            timeout=TIMEOUT
        )

        if response.status_code != 200:
            raise HTTPException(
                status_code=response.status_code,
                detail=response.text
            )

        result = response.json()

        # Track tokens
        if "usage" in result:
            TOKENS_GENERATED.inc(result["usage"].get("completion_tokens", 0))

        return result

    except httpx.RequestError as e:
        logger.error(f"Request to vLLM failed: {e}")
        raise HTTPException(status_code=503, detail="Backend service unavailable")


async def stream_chat_response(payload: dict):
    """Stream chat completion response."""
    async with http_client.stream(
        "POST",
        f"{VLLM_URL}/v1/chat/completions",
        json=payload,
        timeout=TIMEOUT
    ) as response:
        async for chunk in response.aiter_bytes():
            yield chunk


@app.post("/v1/completions")
async def completions(request: CompletionRequest):
    """OpenAI-compatible completions endpoint."""
    logger.info(f"Completion request: model={request.model}, stream={request.stream}")

    try:
        payload = request.model_dump()

        if request.stream:
            return StreamingResponse(
                stream_completion_response(payload),
                media_type="text/event-stream"
            )

        response = await http_client.post(
            f"{VLLM_URL}/v1/completions",
            json=payload,
            timeout=TIMEOUT
        )

        if response.status_code != 200:
            raise HTTPException(
                status_code=response.status_code,
                detail=response.text
            )

        result = response.json()

        # Track tokens
        if "usage" in result:
            TOKENS_GENERATED.inc(result["usage"].get("completion_tokens", 0))

        return result

    except httpx.RequestError as e:
        logger.error(f"Request to vLLM failed: {e}")
        raise HTTPException(status_code=503, detail="Backend service unavailable")


async def stream_completion_response(payload: dict):
    """Stream completion response."""
    async with http_client.stream(
        "POST",
        f"{VLLM_URL}/v1/completions",
        json=payload,
        timeout=TIMEOUT
    ) as response:
        async for chunk in response.aiter_bytes():
            yield chunk


@app.get("/v1/models")
async def list_models():
    """List available models."""
    try:
        response = await http_client.get(f"{VLLM_URL}/v1/models", timeout=10.0)
        if response.status_code == 200:
            return response.json()
        return {"data": [], "object": "list"}
    except httpx.RequestError:
        return {"data": [], "object": "list"}


@app.get("/")
async def root():
    """Root endpoint with API information."""
    return {
        "name": "LLM API Gateway",
        "version": "1.0.0",
        "endpoints": {
            "health": "/health",
            "ready": "/ready",
            "metrics": "/metrics",
            "chat": "/v1/chat/completions",
            "completions": "/v1/completions",
            "models": "/v1/models"
        }
    }


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8080)
```

---

### Step 3: Create API Gateway Dockerfile

Create `docker/api-gateway/requirements.txt`:

```
fastapi==0.109.0
uvicorn[standard]==0.27.0
httpx==0.26.0
pydantic==2.5.3
prometheus-client==0.19.0
python-multipart==0.0.6
```

Create `docker/api-gateway/Dockerfile`:

```dockerfile
# =============================================================================
# API Gateway Dockerfile
# =============================================================================
# Multi-stage build for FastAPI gateway service
# =============================================================================

# -----------------------------------------------------------------------------
# Build stage
# -----------------------------------------------------------------------------
FROM python:3.11-slim AS builder

WORKDIR /build

# Install build dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc \
    && rm -rf /var/lib/apt/lists/*

# Create virtual environment
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

# Install Python dependencies
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# -----------------------------------------------------------------------------
# Production stage
# -----------------------------------------------------------------------------
FROM python:3.11-slim AS production

# Install runtime dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    && rm -rf /var/lib/apt/lists/* \
    && apt-get clean

# Create non-root user
RUN groupadd -r apiuser && useradd -r -g apiuser apiuser

# Copy virtual environment from builder
COPY --from=builder /opt/venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

# Set working directory
WORKDIR /app

# Copy application code
COPY app/ /app/

# Set ownership
RUN chown -R apiuser:apiuser /app

# Environment variables
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    VLLM_HOST="vllm-server" \
    VLLM_PORT="8000" \
    PORT="8080"

# Expose port
EXPOSE 8080

# Health check
HEALTHCHECK --interval=10s --timeout=5s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:8080/health || exit 1

# Switch to non-root user
USER apiuser

# Run the application
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8080", "--workers", "2"]
```

---

### Step 4: Create Trivy Ignore File

Create `docker/.trivyignore`:

```
# Trivy ignore file for known acceptable vulnerabilities
# Format: CVE-ID or package:CVE-ID

# Example entries (uncomment if needed):
# CVE-2023-XXXXX
# package-name:CVE-2023-XXXXX
```

---

### Step 5: Create Build Script

Create `scripts/build-images.sh`:

```bash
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
```

Make executable:
```bash
chmod +x scripts/build-images.sh
```

---

### Step 6: Build Docker Images Locally

Execute the build:

```bash
# Navigate to project root
cd /path/to/autoscaling-llm-kubernetes

# Build images
./scripts/build-images.sh

# Or build individually for debugging:
# docker build -t llm-eks/llm-server:latest docker/llm-server
# docker build -t llm-eks/api-gateway:latest docker/api-gateway
```

**Expected Output:**
```
=== Building LLM Server ===
Building llm-eks/llm-server:latest...
✓ Built llm-eks/llm-server:latest

=== Building API Gateway ===
Building llm-eks/api-gateway:latest...
✓ Built llm-eks/api-gateway:latest

=== Scanning Images ===
Scanning llm-eks/llm-server:latest...
✓ Scan completed for llm-eks/llm-server:latest

=== Built Images ===
REPOSITORY              TAG       IMAGE ID       CREATED         SIZE
llm-eks/api-gateway     latest    xxxxxxxxxxxx   X seconds ago   XXX MB
llm-eks/llm-server      latest    xxxxxxxxxxxx   X seconds ago   XXX GB
```

---

### Step 7: Test API Gateway Locally (Optional)

Test the API gateway locally without vLLM:

```bash
# Run API gateway container
docker run -d --name api-gateway-test \
    -p 8080:8080 \
    -e VLLM_HOST=localhost \
    -e VLLM_PORT=8000 \
    llm-eks/api-gateway:latest

# Test health endpoint
curl http://localhost:8080/health

# Test root endpoint
curl http://localhost:8080/

# Check logs
docker logs api-gateway-test

# Cleanup
docker stop api-gateway-test && docker rm api-gateway-test
```

**Expected Health Response:**
```json
{
    "status": "healthy",
    "vllm_status": "unreachable",
    "timestamp": 1234567890.123
}
```

---

### Step 8: Install Trivy for Security Scanning (Optional)

If Trivy is not installed:

```bash
# Linux
curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin

# macOS
brew install aquasecurity/trivy/trivy

# Windows (using chocolatey)
choco install trivy

# Verify installation
trivy --version

# Scan images
trivy image llm-eks/api-gateway:latest
trivy image llm-eks/llm-server:latest
```

---

### Step 9: Update Documentation

Update `docs/deployment-log.md`:

```markdown
## Prompt 07: Create Docker Images for LLM Server and Gateway

**Date:** [CURRENT TIMESTAMP]
**Status:** Completed

### Docker Images Created

#### LLM Server (vLLM)
- Base Image: vllm/vllm-openai:v0.4.0
- Features:
  - Non-root user
  - Health check endpoint
  - Configurable via environment variables
  - Support for Mistral 7B with INT8 quantization

#### API Gateway (FastAPI)
- Base Image: python:3.11-slim
- Features:
  - Multi-stage build
  - Non-root user
  - Prometheus metrics
  - Health/readiness probes
  - OpenAI-compatible API

### Files Created
- `docker/llm-server/Dockerfile`
- `docker/llm-server/entrypoint.sh`
- `docker/api-gateway/Dockerfile`
- `docker/api-gateway/requirements.txt`
- `docker/api-gateway/app/main.py`
- `docker/.trivyignore`
- `scripts/build-images.sh`

### Build Results
```
llm-eks/llm-server:latest    [SIZE]
llm-eks/api-gateway:latest   [SIZE]
```

### Security Scan Results
[Include Trivy scan summary]

### Notes
[Any issues or observations]
```

---

## Validation Checklist

After completing this prompt, verify:

- [ ] `docker/llm-server/Dockerfile` exists and builds successfully
- [ ] `docker/llm-server/entrypoint.sh` exists and is executable
- [ ] `docker/api-gateway/Dockerfile` exists and builds successfully
- [ ] `docker/api-gateway/app/main.py` exists with all endpoints
- [ ] `docker/api-gateway/requirements.txt` exists
- [ ] `scripts/build-images.sh` exists and is executable
- [ ] Both images build successfully
- [ ] API gateway health endpoint responds (local test)
- [ ] Security scan completes (if Trivy installed)

### Verification Commands

```bash
# Check files exist
ls -la docker/llm-server/
ls -la docker/api-gateway/
ls -la docker/api-gateway/app/

# Build images
./scripts/build-images.sh

# List images
docker images | grep llm-eks

# Test API gateway
docker run -d --name test -p 8080:8080 llm-eks/api-gateway:latest
curl http://localhost:8080/health
docker stop test && docker rm test
```

---

## Deliverables

| File | Purpose | Status |
|------|---------|--------|
| `docker/llm-server/Dockerfile` | vLLM server image | Created |
| `docker/llm-server/entrypoint.sh` | Server startup script | Created |
| `docker/api-gateway/Dockerfile` | API gateway image | Created |
| `docker/api-gateway/requirements.txt` | Python dependencies | Created |
| `docker/api-gateway/app/main.py` | FastAPI application | Created |
| `docker/.trivyignore` | Security scan ignore file | Created |
| `scripts/build-images.sh` | Build automation script | Created |

---

## Next Steps

Proceed to **Prompt 08: Setup ECR and Push Docker Images**

The next prompt will:
1. Configure ECR authentication
2. Tag images for ECR
3. Push images to ECR repositories
4. Verify images in ECR
