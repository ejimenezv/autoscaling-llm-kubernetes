# Observability Documentation

This document describes the monitoring, alerting, and observability setup for the LLM API infrastructure.

## Monitoring Stack

### Components

| Component | Version | Purpose |
|-----------|---------|---------|
| Prometheus | kube-prometheus-stack v79.11.0 | Metrics collection and alerting |
| Grafana | 12.3.0 | Visualization and dashboards |
| Alertmanager | Included | Alert routing and management |
| Node Exporter | Included | Node-level metrics |
| Kube State Metrics | Included | Kubernetes object metrics |
| DCGM Exporter | GPU Operator | NVIDIA GPU metrics |

### Access URLs

| Service | URL | Credentials |
|---------|-----|-------------|
| Grafana | https://grafana.enjimenez.com | admin / LlmMonitor2024! |
| Prometheus | Port-forward to 9090 | N/A |
| Alertmanager | Port-forward to 9093 | N/A |

## Metrics Collection

### ServiceMonitors

| Name | Namespace | Target | Scrape Interval |
|------|-----------|--------|-----------------|
| vllm-server | monitoring | llm-serving/vllm-server:8000 | 15s |
| api-gateway | monitoring | llm-serving/api-gateway:8080 | 15s |

### Key Metrics

#### API Gateway Metrics
- `api_requests_total` - Total API requests by endpoint, method, status
- `api_request_latency_seconds` - Request latency histogram
- `api_requests_in_progress` - Current in-flight requests

#### vLLM Metrics
- `vllm_num_requests_running` - Currently running requests
- `vllm_num_requests_waiting` - Requests in queue
- `vllm_gpu_cache_usage_perc` - GPU KV cache usage
- `vllm_num_preemptions_total` - Request preemptions
- `vllm_time_to_first_token_seconds` - Time to first token histogram
- `vllm_time_per_output_token_seconds` - Inter-token latency

#### GPU Metrics (DCGM)
- `DCGM_FI_DEV_GPU_UTIL` - GPU utilization percentage
- `DCGM_FI_DEV_FB_USED` - GPU memory used (bytes)
- `DCGM_FI_DEV_FB_FREE` - GPU memory free (bytes)
- `DCGM_FI_DEV_GPU_TEMP` - GPU temperature (Celsius)
- `DCGM_FI_DEV_POWER_USAGE` - GPU power consumption (Watts)

---

## Alert Rules

### LLM API Performance Alerts

| Alert | Severity | Threshold | For | Description |
|-------|----------|-----------|-----|-------------|
| LLMHighLatency | warning | P99 > 800ms | 2m | Chat completion latency too high |
| LLMHighErrorRate | warning | >5% 5xx errors | 2m | Too many server errors |
| LLMRequestQueueHigh | warning | >10 waiting | 5m | Request queue building up |

### LLM Pod Health Alerts

| Alert | Severity | Threshold | For | Description |
|-------|----------|-----------|-----|-------------|
| LLMPodRestarting | critical | >3 restarts/10min | 1m | Pod instability detected |
| VLLMNotReady | critical | not ready | 5m | vLLM server unavailable |
| APIGatewayNotReady | warning | not ready | 2m | API Gateway unavailable |
| LLMPodOOMKilled | critical | OOM detected | 0m | Out of memory kill |

### GPU Health Alerts

| Alert | Severity | Threshold | For | Description |
|-------|----------|-----------|-----|-------------|
| GPUMemoryHigh | warning | >95% used | 5m | GPU OOM risk |
| GPUTemperatureHigh | warning | >85°C | 5m | GPU overheating |
| GPUUtilizationLow | info | <10% with vLLM | 15m | Potential waste/issue |

### Infrastructure Alerts

| Alert | Severity | Threshold | For | Description |
|-------|----------|-----------|-----|-------------|
| NoVLLMPods | critical | 0 running | 5m | No inference capacity |
| APIGatewayUnderReplicated | warning | < desired | 5m | Reduced availability |
| PVCAlmostFull | warning | >85% used | 5m | Storage exhaustion risk |

---

## Response Procedures

### LLMHighLatency

**Symptoms:** P99 latency for chat completions exceeds 800ms

**Investigation:**
1. Check GPU utilization: `DCGM_FI_DEV_GPU_UTIL`
2. Check request queue depth: `vllm_num_requests_waiting`
3. Check KV cache usage: `vllm_gpu_cache_usage_perc`
4. Review recent pod restarts or OOM events

**Resolution:**
- If GPU util high + queue building: Scale up vLLM replicas
- If KV cache high: Reduce `max_model_len` or add replicas
- If neither: Check for network issues or downstream problems

### LLMPodRestarting

**Symptoms:** Pod has restarted more than 3 times in 10 minutes

**Investigation:**
1. Check pod logs: `kubectl logs <pod> -n llm-serving --previous`
2. Check for OOM kills: `kubectl describe pod <pod>`
3. Check GPU errors: `kubectl logs -n gpu-operator <dcgm-pod>`

**Resolution:**
- OOM: Increase memory limits or reduce batch size
- GPU errors: Check NVIDIA driver logs, may need node replacement
- Application crash: Review logs for root cause

### VLLMNotReady

**Symptoms:** vLLM pod not ready for 5+ minutes

**Investigation:**
1. Check pod status: `kubectl get pod -n llm-serving`
2. Check events: `kubectl describe pod <pod>`
3. Check startup probe: May be loading model

**Resolution:**
- Model loading: Wait for completion (can take 3-5 min)
- GPU not available: Check node scaling
- Image pull issues: Verify ECR access

### GPUMemoryHigh

**Symptoms:** GPU memory usage above 95%

**Investigation:**
1. Check KV cache: `vllm_gpu_cache_usage_perc`
2. Check concurrent requests: `vllm_num_requests_running`
3. Check batch sizes in requests

**Resolution:**
- Reduce `max_model_len` in vLLM config
- Scale to more replicas to distribute load
- Implement request queuing/throttling

### NoVLLMPods

**Symptoms:** No vLLM pods in Running state

**Investigation:**
1. Check deployment: `kubectl get deploy -n llm-serving`
2. Check node availability: `kubectl get nodes -l nvidia.com/gpu`
3. Check cluster autoscaler logs

**Resolution:**
- Node scaling issue: Check ASG limits and autoscaler logs
- Resource exhaustion: Check quotas and limits
- Image issues: Verify ECR repository and image tags

---

## Grafana Dashboards

### Recommended Dashboards

1. **NVIDIA DCGM Exporter** (ID: 12239)
   - GPU utilization, memory, temperature
   - Import via Grafana UI

2. **Kubernetes / Compute Resources / Pod**
   - Pre-installed with kube-prometheus-stack
   - CPU, memory, network per pod

3. **Custom LLM Dashboard** (to be created)
   - Request latency distribution
   - Tokens per second
   - Queue depth over time
   - Error rates by endpoint

### Creating Custom Dashboards

```bash
# Access Grafana
kubectl port-forward svc/prometheus-grafana 3000:80 -n monitoring

# Or via URL
https://grafana.enjimenez.com
```

---

## Prometheus Queries

### Common PromQL Queries

```promql
# Chat completion P99 latency
histogram_quantile(0.99, rate(api_request_latency_seconds_bucket{endpoint="/v1/chat/completions"}[5m]))

# Request rate per second
rate(api_requests_total[5m])

# Error rate percentage
sum(rate(api_requests_total{status=~"5.."}[5m])) / sum(rate(api_requests_total[5m])) * 100

# GPU utilization
DCGM_FI_DEV_GPU_UTIL

# GPU memory usage percentage
DCGM_FI_DEV_FB_USED / (DCGM_FI_DEV_FB_USED + DCGM_FI_DEV_FB_FREE) * 100

# vLLM queue depth
sum(vllm_num_requests_waiting)

# Tokens per second (if metric available)
rate(vllm_generation_tokens_total[5m])
```

---

## Maintenance

### Checking Alert Status

```bash
# Port-forward to Prometheus
kubectl port-forward svc/prometheus-kube-prometheus-prometheus 9090:9090 -n monitoring

# View alerts in browser
# http://localhost:9090/alerts
```

### Silencing Alerts

Use Alertmanager UI or API to silence alerts during maintenance:

```bash
# Port-forward to Alertmanager
kubectl port-forward svc/prometheus-kube-prometheus-alertmanager 9093:9093 -n monitoring

# Access http://localhost:9093
```

### Updating Alert Rules

1. Edit `kubernetes/monitoring/alerting-rules.yaml`
2. Apply changes: `kubectl apply -f kubernetes/monitoring/alerting-rules.yaml`
3. Prometheus reloads automatically

---

## Storage

### Prometheus Data Retention

| Setting | Value |
|---------|-------|
| Retention Time | 7 days |
| Retention Size | 8GB |
| Storage Class | gp2 |
| Volume Size | 10Gi |

### Alertmanager Storage

| Setting | Value |
|---------|-------|
| Storage Class | gp2 |
| Volume Size | 2Gi |
