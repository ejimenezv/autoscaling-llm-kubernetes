# 02 - Model Selection and Infrastructure Requirements

## Model Comparison Analysis

### Available Open-Source Models

| Model | Parameters | Base VRAM | INT8 VRAM | Throughput* | License |
|-------|------------|-----------|-----------|-------------|---------|
| Llama 3 8B | 8B | ~16GB | ~8GB | 35 tok/s | Llama 3 |
| Llama 3 70B | 70B | ~140GB | ~70GB | 15 tok/s | Llama 3 |
| Mistral 7B | 7B | ~14GB | ~7GB | 40 tok/s | Apache 2.0 |
| Mistral 8x22B MoE | 141B | ~280GB | ~140GB | 20 tok/s | Apache 2.0 |
| Gemma 2B | 2B | ~4GB | ~2GB | 60 tok/s | Gemma |
| Gemma 7B | 7B | ~14GB | ~7GB | 38 tok/s | Gemma |
| Qwen 2.5 7B | 7B | ~14GB | ~7GB | 42 tok/s | Apache 2.0 |

*Throughput estimates on A10G GPU with vLLM, batch size 1

---

## Selected Model: Mistral 7B Instruct v0.2

### Justification

1. **VRAM Efficiency**
   - Full precision (FP16): ~14GB
   - INT8 Quantization: ~7GB
   - Fits comfortably in A10G (24GB) with room for KV cache

2. **Performance**
   - Strong instruction-following capability
   - Competitive with larger models on benchmarks
   - Fast inference due to moderate size

3. **Licensing**
   - Apache 2.0 license
   - No commercial restrictions
   - Open weights, no gating

4. **Community Support**
   - Excellent vLLM integration
   - Well-documented
   - Active community

### Alternative: Gemma 2B (Cost-Optimized)
If cost is the primary concern, Gemma 2B offers:
- Significantly lower VRAM (~2GB INT8)
- Higher throughput (~60 tok/s)
- Could run on smaller GPU instances
- Trade-off: Lower quality outputs

---

## Quantization Strategy

### Selected: INT8 (8-bit Integer)

| Quantization | VRAM | Quality Loss | Throughput Impact |
|--------------|------|--------------|-------------------|
| FP16 (none) | 14GB | 0% | Baseline |
| INT8 | 7GB | <1% | +10-15% |
| INT4 (AWQ) | 4GB | 2-5% | +20-25% |
| INT4 (GPTQ) | 4GB | 2-5% | +15-20% |

**Decision:** INT8 provides the best balance of quality preservation and memory efficiency for our use case.

### vLLM Quantization Configuration
```python
# vLLM will use bitsandbytes for INT8
--quantization bitsandbytes
--load-format bitsandbytes
--dtype float16
```

---

## Serving Engine: vLLM

### Why vLLM?

1. **Continuous Batching**
   - Dynamically batches incoming requests
   - Maximizes GPU utilization
   - Reduces average latency under load

2. **PagedAttention**
   - Efficient KV cache management
   - Supports longer context lengths
   - Reduces memory fragmentation

3. **OpenAI-Compatible API**
   - Drop-in replacement for OpenAI API
   - Simplifies client integration
   - Supports streaming responses

4. **Production Ready**
   - Battle-tested at scale
   - Active development
   - Excellent documentation

### Comparison with Alternatives

| Feature | vLLM | TGI | SGLang | Ollama |
|---------|------|-----|--------|--------|
| Continuous Batching | Yes | Yes | Yes | No |
| OpenAI API | Yes | Partial | Yes | Yes |
| Quantization | Yes | Yes | Yes | Yes |
| Production Ready | Yes | Yes | Beta | Dev |
| Kubernetes Support | Excellent | Good | Good | Fair |

---

## GPU Instance Selection

### Primary: g5.xlarge (NVIDIA A10G)

| Specification | Value |
|--------------|-------|
| GPU | 1x NVIDIA A10G |
| VRAM | 24 GB GDDR6 |
| vCPU | 4 |
| Memory | 16 GB |
| Network | Up to 10 Gbps |
| On-Demand Price | $1.006/hour |
| Spot Price | $0.40-0.60/hour |

### Why A10G?

1. **VRAM Capacity**
   - 24GB fits Mistral 7B INT8 (7GB) + KV cache (up to 15GB)
   - Room for batch processing

2. **Cost Efficiency**
   - Best price/performance for 7B models
   - 50-60% savings with spot instances

3. **Availability**
   - Good spot availability in us-east-1
   - Part of g5 family (newer, efficient)

### Alternative Comparison

| Instance | GPU | VRAM | On-Demand | Spot | Use Case |
|----------|-----|------|-----------|------|----------|
| g5.xlarge | A10G | 24GB | $1.006 | $0.40 | Our choice |
| g5.2xlarge | A10G | 24GB | $1.212 | $0.50 | More CPU needed |
| g4dn.xlarge | T4 | 16GB | $0.526 | $0.16 | Smaller models |
| p3.2xlarge | V100 | 16GB | $3.06 | $0.92 | Legacy, expensive |

---

## Infrastructure Requirements Summary

### Minimum Configuration (Development)
```yaml
GPU Nodes:
  type: g5.xlarge
  min: 0
  max: 1
  spot: true

System Nodes:
  type: t3.medium
  min: 1
  max: 2
  spot: false

Model: mistralai/Mistral-7B-Instruct-v0.2
Quantization: INT8
Max Tokens: 4096
```

### Production Configuration (Reference)
```yaml
GPU Nodes:
  type: g5.xlarge
  min: 1
  max: 4
  spot: true (with on-demand fallback)

System Nodes:
  type: t3.large
  min: 2
  max: 4
  spot: false

Model: mistralai/Mistral-7B-Instruct-v0.2
Quantization: INT8
Max Tokens: 8192
```

---

## Expected Performance Metrics

Based on A10G + Mistral 7B INT8 + vLLM:

| Metric | Expected Value | Notes |
|--------|---------------|-------|
| Tokens/s (single request) | 35-45 | Depends on prompt length |
| Tokens/s (batched) | 100-150 | With continuous batching |
| Time to First Token | 100-200ms | Cold: 2-5s (model load) |
| Requests/s | 8-15 | Depends on output length |
| GPU Utilization | 60-85% | Under load |
| GPU Memory Usage | 15-20GB | Model + KV cache |

---

## Model Loading Configuration

### vLLM Server Arguments
```bash
python -m vllm.entrypoints.openai.api_server \
    --model mistralai/Mistral-7B-Instruct-v0.2 \
    --quantization bitsandbytes \
    --dtype float16 \
    --max-model-len 4096 \
    --gpu-memory-utilization 0.9 \
    --max-num-batched-tokens 8192 \
    --max-num-seqs 64 \
    --port 8000 \
    --host 0.0.0.0
```

### Environment Variables
```bash
HF_TOKEN=<required for gated models>
CUDA_VISIBLE_DEVICES=0
NCCL_DEBUG=WARN
```

---

## References

- Mistral AI: https://mistral.ai/
- vLLM Performance: https://blog.vllm.ai/
- AWS g5 Instances: https://aws.amazon.com/ec2/instance-types/g5/
- HuggingFace Model Card: https://huggingface.co/mistralai/Mistral-7B-Instruct-v0.2
