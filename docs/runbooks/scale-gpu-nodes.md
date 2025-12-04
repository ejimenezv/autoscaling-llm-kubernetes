# Runbook: Scale GPU Nodes

## Trigger
- Manual request for scaling
- Alert: GPUMemoryHigh

## Procedure

### Scale Up
```bash
# Option 1: Scale deployment (triggers node scaling)
kubectl scale deployment vllm-server -n llm-serving --replicas=2

# Option 2: Modify HPA max
kubectl patch hpa vllm-server-hpa -n llm-serving -p '{"spec":{"maxReplicas":3}}'
```

### Scale Down
```bash
kubectl scale deployment vllm-server -n llm-serving --replicas=1
# Wait 10 minutes for node to scale down
```

## Verification
```bash
kubectl get nodes -l node.kubernetes.io/purpose=gpu
kubectl get pods -n llm-serving
```
