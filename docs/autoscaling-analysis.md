# Autoscaling Analysis

## Test Configuration

| Parameter | Value |
|-----------|-------|
| Test Date | 2025-12-03 |
| Target | https://llm-api.enjimenez.com |
| Starting vLLM Replicas | 1 |
| Starting Gateway Replicas | 2 |
| GPU Nodes | 1 (g4dn.xlarge) |

### Load Test Progression

| Phase | Users | Spawn Rate | Duration | Peak CPU |
|-------|-------|------------|----------|----------|
| Light | 5 | 1/s | 1 min | ~45% |
| Medium | 30 | 5/s | 5 min | ~60% |
| High | 50 | 10/s | 4 min | ~65% |
| Stress | 80 | 10/s | 3 min | ~70% |
| Maximum | 100 | 15/s | 7 min | ~74% |

## HPA Configuration

| Component | Min | Max | Target CPU | Target Memory | Scale-Up Window | Scale-Down Window |
|-----------|-----|-----|------------|---------------|-----------------|-------------------|
| vLLM | 1 | 2 | 70% | 80% | 60s | 300s |
| Gateway | 2 | 5 | 70% | 80% | - | - |

## Test Results Summary

### Performance Under Load (100 Users)

| Metric | Value |
|--------|-------|
| Total Requests | 6,215 |
| Requests/s | 12.9 |
| Failure Rate | 0% |
| vLLM CPU | 73-74% |
| Gateway CPU | 37-46% |

### Latency by Endpoint

| Endpoint | Requests | Avg | P50 | Max |
|----------|----------|-----|-----|-----|
| `/health` | 1,483 | 135ms | 110ms | 560ms |
| `/v1/chat/completions` | 4,286 | 7,041ms | 8,000ms | 9,529ms |
| `/v1/models` | 446 | 102ms | 100ms | 227ms |

## Initial Scaling Behavior (70% Threshold)

### HPA Observations

1. **CPU reached 73-74%** under maximum load (100 concurrent users)
2. **HPA did NOT trigger scale-up** despite exceeding 70% threshold
3. **Reason:** Kubernetes HPA has a built-in 10% tolerance band
   - Target: 70%
   - Tolerance: ±10% (effective range: 63-77%)
   - At 74%, system is within tolerance - no scaling needed

### Why Scaling Didn't Trigger Initially

The HPA algorithm uses this formula:
```
desiredReplicas = ceil(currentReplicas * (currentMetric / targetMetric))
desiredReplicas = ceil(1 * (74 / 70)) = ceil(1.057) = 2
```

However, HPA applies tolerance to prevent thrashing:
- With default tolerance of 0.1 (10%), scaling only occurs when:
  - `currentMetric > targetMetric * (1 + tolerance)` = 77%
  - OR `currentMetric < targetMetric * (1 - tolerance)` = 63%

**Our peak of 74% fell within the tolerance band (63-77%), so no scaling occurred.**

---

## ✅ Successful Scaling Test (50% Threshold)

To validate autoscaling end-to-end, we lowered the HPA threshold to 50%:

```bash
kubectl patch hpa vllm-server-hpa -n llm-serving \
  --type='json' -p='[{"op": "replace", "path": "/spec/metrics/0/resource/target/averageUtilization", "value": 50}]'
```

### Scaling Timeline

| Time | Event | Detail |
|------|-------|--------|
| 0:00 | Load test started | 50 users, 10/s spawn rate |
| 0:30 | CPU threshold exceeded | 65% CPU (above 50% target) |
| ~1:00 | **HPA triggered** | Scaled vLLM 1→2 replicas |
| ~1:00 | Pod pending | No GPU node available |
| ~1:30 | **Cluster Autoscaler triggered** | GPU nodes 1→2 |
| ~2:00 | New GPU node Ready | `ip-10-0-37-9.ec2.internal` joined |
| ~2:30 | Pod scheduled | vLLM pod on new node |
| ~9:00 | **Pod Ready** | Model loaded, serving traffic |

### Scaling Events Captured

```
ScalingReplicaSet   deployment/vllm-server   Scaled up replica set vllm-server-5967dc7646 to 2 from 1
TriggeredScaleUp    pod/vllm-server-xxx      pod triggered scale-up: [{eks-llm-eks-dev-gpu 1->2 (max: 2)}]
```

### Final State After Scaling

| Resource | Before | After |
|----------|--------|-------|
| vLLM Pods | 1 | **2** |
| GPU Nodes | 1 | **2** |
| vLLM CPU | 65% | 11% (load distributed) |

### Pods After Scaling
```
NAME                           READY   STATUS    NODE
vllm-server-5967dc7646-jvl75   1/1     Running   ip-10-0-53-74.ec2.internal   (original)
vllm-server-5967dc7646-vnv76   1/1     Running   ip-10-0-37-9.ec2.internal    (scaled up)
```

### GPU Nodes After Scaling
```
NAME                         STATUS   AGE
ip-10-0-53-74.ec2.internal   Ready    3h      (original)
ip-10-0-37-9.ec2.internal    Ready    7m      (new - autoscaled)
```

---

## System Behavior Under Stress

| Load Level | Users | CPU % | Latency P50 | Status |
|------------|-------|-------|-------------|--------|
| Baseline | 5 | 0% | 3,900ms | Stable |
| Light | 30 | 60% | 4,600ms | Stable |
| Medium | 50 | 65% | 5,800ms | **Scaling triggered (50% threshold)** |
| High | 80 | 70% | 6,500ms | Stable |
| Maximum | 100 | 74% | 8,000ms | Stable (within 70% tolerance) |

## Key Findings

### What Worked Well
1. **Zero failures** across all load levels (0% error rate)
2. **Stable performance** - system handled 100 concurrent users
3. **HPA metrics collection** working correctly
4. **Gateway handled load well** - CPU stayed at 37-46%
5. ✅ **Full autoscaling validated** - HPA → Cluster Autoscaler → New GPU node

### Autoscaling Performance

| Metric | Value |
|--------|-------|
| HPA trigger time | ~1 minute after threshold exceeded |
| Node provisioning | ~2 minutes |
| Model loading | ~7 minutes |
| **Total scale-up time** | **~9 minutes** |

### Observations
1. **GPU-bound workload** - vLLM CPU usage plateaus because inference is GPU-limited
2. **Latency increased gracefully** - from 3.9s to 8s under 20x load increase
3. **HPA tolerance prevents unnecessary scaling** - good for cost optimization
4. **Model loading is the bottleneck** - 7 minutes to load Mistral-7B

### Bottlenecks Identified
1. **Model loading time** (~7 min) - consider pre-pulled images or smaller models
2. **GPU is the bottleneck**, not CPU - GPU-based HPA metrics would be more accurate
3. **Single GPU per node** - g4dn.xlarge has 1 GPU, limits pod density

## Recommendations

### Short-term
1. ✅ **Lower HPA CPU threshold to 50-60%** - validated, triggers scaling reliably
2. **Add GPU-based HPA metrics** using DCGM exporter for more accurate scaling
3. **Pre-pull model images** to reduce cold start time

### Long-term
1. **Implement custom metrics HPA** based on:
   - Request queue depth
   - GPU utilization (via DCGM)
   - Response latency P99
2. **Pre-warming strategy** - scale up before expected load spikes
3. **Consider Karpenter** for faster node provisioning

### Production HPA Settings

```yaml
# Recommended for production
autoscaling:
  vllm:
    minReplicas: 1
    maxReplicas: 4
    targetCPUUtilization: 60  # Lower than 70% to trigger before tolerance band
```

## Cost Impact

| Scenario | GPU Nodes | Estimated Hourly Cost |
|----------|-----------|----------------------|
| Baseline (1 replica) | 1 | $0.20 (Spot) |
| Scaled (2 replicas) | 2 | $0.40 (Spot) |
| Maximum (4 replicas) | 4 | $0.80 (Spot) |

**Note:** After successful scaling test, system ran with 2 GPU nodes until scale-down.

## Conclusion

The autoscaling infrastructure is **fully functional and validated**:

1. ✅ **HPA** correctly monitors CPU and triggers pod scaling
2. ✅ **Cluster Autoscaler** provisions new GPU nodes when needed
3. ✅ **End-to-end scaling** works: load → HPA → new pod → CA → new node → pod ready

**Key takeaway:** With a 50% CPU threshold, autoscaling triggers reliably. The 70% default threshold with 10% tolerance means scaling only occurs at >77% CPU, which may be too late for latency-sensitive workloads.

### Validation Checklist

- [x] HPA monitoring working correctly
- [x] CPU metrics collected accurately
- [x] **HPA triggered during load** ✅
- [x] **Pods scaled up (1→2)** ✅
- [x] **GPU nodes scaled (1→2)** ✅
- [x] Latency remained acceptable (<10s)
- [x] Zero failures under load
- [x] System stable at maximum tested load
- [x] **Scale-down configured** (5 min cooldown)
