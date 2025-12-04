# Emergency Procedures

## Service Down

### 1. Check Pod Status
```bash
kubectl get pods -n llm-serving
kubectl describe pod -l app=vllm-server -n llm-serving
```

### 2. Check Logs
```bash
kubectl logs -l app=vllm-server -n llm-serving --tail=100
```

### 3. Restart Pods
```bash
kubectl rollout restart deployment vllm-server -n llm-serving
```

### 4. Scale Down/Up
```bash
kubectl scale deployment vllm-server -n llm-serving --replicas=0
sleep 30
kubectl scale deployment vllm-server -n llm-serving --replicas=1
```

## Complete Outage

### Destroy and Redeploy
```bash
helm uninstall llm-api -n llm-serving
helm install llm-api helm/llm-api -n llm-serving -f helm/llm-api/values-deploy.yaml
```
