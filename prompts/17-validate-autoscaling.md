# Prompt 17: Validate Autoscaling Behavior

## Context

Load testing infrastructure is ready. Now we validate autoscaling behavior.

**Previous Work:** Load tests created (Prompt 16)

## Objectives

1. Run sustained load to trigger autoscaling
2. Monitor HPA and cluster autoscaler
3. Document scaling behavior
4. Capture metrics during scaling

## Actions

### Step 1: Monitor Setup

Open multiple terminals:

**Terminal 1 - HPA:**
```bash
kubectl get hpa -n llm-serving -w
```

**Terminal 2 - Pods:**
```bash
kubectl get pods -n llm-serving -w
```

**Terminal 3 - Nodes:**
```bash
kubectl get nodes -w
```

**Terminal 4 - Cluster Autoscaler:**
```bash
kubectl logs -n kube-system -l app.kubernetes.io/name=cluster-autoscaler -f --tail=50
```

### Step 2: Run Scaling Load Test

```bash
# Higher load to trigger scaling
USERS=30 SPAWN_RATE=5 DURATION=15m ./load-tests/run-load-test.sh
```

### Step 3: Capture Scaling Events

```bash
# Get scaling events
kubectl get events -n llm-serving --sort-by='.lastTimestamp' | grep -E "(Scaled|Pulling|Created|Started)"

# Save to file
kubectl get events -n llm-serving --sort-by='.lastTimestamp' > load-tests/results/scaling-events.txt
```

### Step 4: Document Scaling Behavior

Create `docs/autoscaling-analysis.md`:

```markdown
# Autoscaling Analysis

## Test Configuration
- Load: 30 concurrent users
- Duration: 15 minutes
- Starting replicas: vLLM=1, Gateway=2

## Scaling Timeline

| Time | Event | Detail |
|------|-------|--------|
| 0:00 | Test started | 30 users ramping |
| X:XX | HPA triggered | CPU > 70% |
| X:XX | Pod scaling | vLLM 1→2 |
| X:XX | Node scaling | GPU node requested |
| X:XX | Node ready | New GPU node online |
| X:XX | Pod scheduled | vLLM on new node |
| X:XX | Pod ready | Second vLLM serving |

## Metrics During Scaling

### Before Scaling
- Requests/s: X.X
- P99 Latency: XXms
- GPU Util: XX%

### After Scaling
- Requests/s: X.X
- P99 Latency: XXms
- GPU Util: XX%

## Scale-Down Behavior
- Cooldown period: 5 minutes
- Scale-down time: X:XX
- GPU node terminated: X:XX

## Observations
[Notes on scaling behavior, bottlenecks, etc.]
```

### Step 5: Create Scaling Test Script

Create `scripts/test-autoscaling.sh`:

```bash
#!/bin/bash
echo "=============================================="
echo "Autoscaling Test"
echo "=============================================="

# Record initial state
echo "Initial state:"
kubectl get hpa -n llm-serving
kubectl get pods -n llm-serving
kubectl get nodes -l node.kubernetes.io/purpose=gpu

# Start load test in background
echo ""
echo "Starting load test (30 users, 15 minutes)..."
USERS=30 SPAWN_RATE=5 DURATION=15m ./load-tests/run-load-test.sh &
LOAD_PID=$!

# Monitor scaling every 30 seconds
for i in {1..30}; do
    sleep 30
    echo ""
    echo "=== Check $i ($(date)) ==="
    kubectl get hpa -n llm-serving --no-headers
    kubectl get pods -n llm-serving --no-headers | wc -l
    kubectl get nodes -l node.kubernetes.io/purpose=gpu --no-headers | wc -l
done

wait $LOAD_PID

echo ""
echo "Final state:"
kubectl get hpa -n llm-serving
kubectl get pods -n llm-serving
kubectl get nodes

echo "=============================================="
echo "Test complete. Check results directory."
```

---

## Validation Checklist

- [ ] HPA triggered during load
- [ ] Pods scaled up
- [ ] GPU nodes scaled (if needed)
- [ ] Latency remained acceptable
- [ ] Scale-down occurred after load
- [ ] Scaling timeline documented

---

## Next Steps

Proceed to **Prompt 18: Cost Analysis and Optimization**
