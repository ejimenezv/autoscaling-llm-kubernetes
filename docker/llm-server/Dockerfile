# =============================================================================
# vLLM Server Dockerfile
# =============================================================================
# Multi-stage build for vLLM with Mistral 7B support
# Optimized for NVIDIA A10G (24GB VRAM)
# =============================================================================

# -----------------------------------------------------------------------------
# Build stage - Install dependencies
# -----------------------------------------------------------------------------
FROM vllm/vllm-openai:v0.5.5 AS base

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

# Keep the original working directory from vllm-openai image (/workspace)
# This is required for Python to find the vllm module

# Copy entrypoint script to /workspace
COPY entrypoint.sh /workspace/entrypoint.sh
RUN chmod +x /workspace/entrypoint.sh

# Create directory for model cache
RUN mkdir -p /root/.cache/huggingface

# Environment variables for vLLM
ENV MODEL_NAME="mistralai/Mistral-7B-Instruct-v0.2" \
    QUANTIZATION="none" \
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

# Entrypoint
ENTRYPOINT ["/workspace/entrypoint.sh"]
