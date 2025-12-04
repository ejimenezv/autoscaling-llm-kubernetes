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
exec python3 -m vllm.entrypoints.openai.api_server "${ARGS[@]}"
