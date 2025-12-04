# 03 - LLM Design Patterns Selection and Analysis

## Selected Patterns

For this project, we implement the following patterns:

1. **Primary:** Batching Pattern with Continuous Batching (vLLM native)
2. **Secondary:** Request Routing Pattern (for future multi-model support)

---

## Pattern 1: Continuous Batching Pattern

### Description

Continuous batching (also called "iteration-level batching") is a technique where new requests can join an ongoing batch at any point during generation, rather than waiting for the current batch to complete.

### How It Works

```mermaid
sequenceDiagram
    participant C1 as Client 1
    participant C2 as Client 2
    participant C3 as Client 3
    participant S as vLLM Server
    participant G as GPU

    C1->>S: Request (prompt: 50 tokens)
    S->>G: Start batch [C1]
    Note over G: Generating tokens...
    C2->>S: Request (prompt: 30 tokens)
    S->>G: Add to batch [C1, C2]
    Note over G: Continue generating...
    G-->>S: C1 complete (100 tokens)
    S-->>C1: Response
    C3->>S: Request (prompt: 40 tokens)
    S->>G: Continue batch [C2, C3]
    Note over G: Continue generating...
    G-->>S: C2 complete (80 tokens)
    S-->>C2: Response
    G-->>S: C3 complete (60 tokens)
    S-->>C3: Response
```

### Implementation in vLLM

vLLM implements continuous batching natively through:

1. **PagedAttention:** Efficient KV cache management allowing dynamic batch sizes
2. **Iteration-level scheduling:** Requests join/leave batches at token boundaries
3. **Memory optimization:** Only allocates memory for active sequences

### Configuration Parameters

```yaml
# vLLM continuous batching settings
max-num-batched-tokens: 8192  # Max tokens in a single batch
max-num-seqs: 64              # Max concurrent sequences
scheduling-policy: fcfs       # First-come-first-serve
```

### Trade-offs

| Advantage | Disadvantage |
|-----------|--------------|
| Higher throughput (2-3x) | Slightly higher per-request latency |
| Better GPU utilization | More complex memory management |
| Lower average wait time | Requires PagedAttention support |
| Efficient under variable load | Cold start for first request |

### Impact on Kubernetes Autoscaling

1. **HPA Configuration:**
   - Scale based on GPU utilization, not request count
   - Higher threshold (70-80%) since batching improves efficiency
   - Longer stabilization window (batching smooths load)

2. **Resource Requests:**
   - Request full GPU memory (24GB for A10G)
   - Memory scales with `max-num-batched-tokens`

3. **Scaling Behavior:**
   - Fewer pods needed due to batching efficiency
   - Scale up when batch queue depth increases
   - Scale down when GPU utilization drops

---

## Pattern 2: Request Routing Pattern (Inference Router)

### Description

Route requests to different models/deployments based on request characteristics (complexity, length, urgency).

### Architecture Diagram

```mermaid
flowchart TD
    A[Client Request] --> B[API Gateway]
    B --> C{Request Classifier}
    C -->|Simple/Short| D[Small Model<br/>Gemma 2B]
    C -->|Complex/Long| E[Large Model<br/>Mistral 7B]
    C -->|Specialized| F[Domain Model]
    D --> G[Response]
    E --> G
    F --> G
```

### Implementation Considerations

For this project, we prepare the infrastructure for routing but deploy a single model:

```yaml
# Future routing configuration (not implemented in MVP)
routing:
  enabled: false  # Set to true for multi-model
  rules:
    - condition: "prompt_tokens < 50"
      target: "gemma-2b"
    - condition: "prompt_tokens >= 50"
      target: "mistral-7b"
```

### Trade-offs

| Advantage | Disadvantage |
|-----------|--------------|
| Cost optimization (use smaller models when possible) | Additional complexity |
| Latency optimization (fast response for simple queries) | Requires request analysis |
| Resource efficiency | Multiple deployments to manage |
| Graceful degradation | Routing logic overhead |

### Impact on Kubernetes Autoscaling

1. **Multiple HPAs:** Each model deployment has its own HPA
2. **Differentiated Scaling:** Small model scales more aggressively
3. **Cost Savings:** Small model pods are cheaper to scale

---

## Pattern 3: Guardrail Pattern (Optional Enhancement)

### Description

Add input/output validation to ensure safe and appropriate model responses.

### Architecture

```mermaid
flowchart LR
    A[Request] --> B[Input Guardrail]
    B -->|Valid| C[LLM]
    B -->|Invalid| D[Reject Response]
    C --> E[Output Guardrail]
    E -->|Safe| F[Response]
    E -->|Unsafe| G[Filtered Response]
```

### Implementation Status

**Not implemented in MVP** - Can be added via:
- NVIDIA NeMo Guardrails
- Custom FastAPI middleware
- Dedicated guardrail service

---

## Optimization Strategies Summary

### Latency Optimization
1. Continuous batching reduces queue wait times
2. INT8 quantization speeds up inference
3. GPU memory pre-allocation avoids fragmentation
4. Streaming responses for perceived latency

### Throughput Optimization
1. Continuous batching maximizes GPU utilization
2. Aggressive batching parameters (`max-num-seqs: 64`)
3. Efficient KV cache management (PagedAttention)
4. Multiple workers for parallel processing

### Cost Optimization
1. Spot instances (50-60% savings)
2. Scale-to-zero GPU nodes
3. INT8 quantization (smaller model, faster inference)
4. Efficient batching (fewer pods needed)
5. Future: Request routing to smaller models

---

## Pattern Selection Justification Matrix

| Criterion | Continuous Batching | Request Routing | Guardrails |
|-----------|:------------------:|:---------------:|:----------:|
| MVP Priority | High | Low | Low |
| Implementation Complexity | Native (vLLM) | Medium | Medium |
| Cost Impact | High (positive) | Medium (positive) | Low |
| Latency Impact | Medium (positive) | Low | Negative |
| Required for Project | Yes | No | No |

---

## Implementation Checklist

### Continuous Batching (Implemented)
- [x] vLLM server with continuous batching enabled
- [x] Optimized batch parameters
- [x] PagedAttention enabled
- [x] GPU memory utilization configured
- [ ] Batch metrics exposed to Prometheus

### Request Routing (Future)
- [ ] Gateway routing logic
- [ ] Multiple model deployments
- [ ] Request classification
- [ ] Routing metrics

### Guardrails (Future)
- [ ] Input validation middleware
- [ ] Output filtering
- [ ] Logging and alerting

---

## References

- vLLM Continuous Batching: https://docs.vllm.ai/en/latest/serving/engine_args.html
- PagedAttention Paper: https://arxiv.org/abs/2309.06180
- LLM Inference Patterns: https://www.anyscale.com/blog/continuous-batching-llm-inference
