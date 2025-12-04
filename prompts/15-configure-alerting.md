# Prompt 15: Configure Alerting Rules

## Context

Prometheus and Grafana are deployed. Now we configure alerting.

**Previous Work:** Monitoring stack deployed (Prompt 14)

## Objectives

1. Create PrometheusRules for LLM alerts
2. Configure alerting thresholds
3. Document alert definitions
4. Test alert firing

## Actions

### Step 1: Create Alert Rules

Create `kubernetes/monitoring/alerting-rules.yaml`:

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: llm-alerts
  namespace: monitoring
  labels:
    release: prometheus
spec:
  groups:
    - name: llm-api-alerts
      interval: 30s
      rules:
        # High Latency Alert
        - alert: LLMHighLatency
          expr: histogram_quantile(0.99, rate(api_request_latency_seconds_bucket{endpoint="/v1/chat/completions"}[5m])) > 0.8
          for: 2m
          labels:
            severity: warning
          annotations:
            summary: "High API latency detected"
            description: "P99 latency is {{ $value }}s, threshold is 800ms"

        # Pod Restarts Alert
        - alert: LLMPodRestarting
          expr: increase(kube_pod_container_status_restarts_total{namespace="llm-serving"}[10m]) > 3
          for: 1m
          labels:
            severity: critical
          annotations:
            summary: "LLM pod restarting frequently"
            description: "Pod {{ $labels.pod }} has restarted {{ $value }} times"

        # High Error Rate
        - alert: LLMHighErrorRate
          expr: rate(api_requests_total{status=~"5.."}[5m]) / rate(api_requests_total[5m]) > 0.05
          for: 2m
          labels:
            severity: warning
          annotations:
            summary: "High error rate on LLM API"
            description: "Error rate is {{ $value | humanizePercentage }}"

        # GPU Memory Alert
        - alert: GPUMemoryHigh
          expr: DCGM_FI_DEV_FB_USED / DCGM_FI_DEV_FB_FREE > 0.95
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "GPU memory usage high"
            description: "GPU memory usage is above 95%"

        # vLLM Pod Not Ready
        - alert: VLLMNotReady
          expr: kube_pod_status_ready{namespace="llm-serving", pod=~"vllm.*"} == 0
          for: 5m
          labels:
            severity: critical
          annotations:
            summary: "vLLM server not ready"
            description: "vLLM pod {{ $labels.pod }} is not ready"
```

Apply:
```bash
kubectl apply -f kubernetes/monitoring/alerting-rules.yaml

# Verify rules
kubectl get prometheusrules -n monitoring
```

### Step 2: Verify Alerts in Prometheus

```bash
# Port-forward to Prometheus
kubectl port-forward svc/prometheus-kube-prometheus-prometheus 9090:9090 -n monitoring

# Check alerts at http://localhost:9090/alerts
```

### Step 3: Document Alert Definitions

Update `docs/06-observability.md`:

```markdown
# Observability Documentation

## Alert Rules

| Alert | Severity | Threshold | Description |
|-------|----------|-----------|-------------|
| LLMHighLatency | warning | P99 > 800ms | API latency too high |
| LLMPodRestarting | critical | >3 restarts/10min | Pod instability |
| LLMHighErrorRate | warning | >5% errors | Too many 5xx errors |
| GPUMemoryHigh | warning | >95% used | GPU OOM risk |
| VLLMNotReady | critical | not ready 5m | Service unavailable |

## Response Procedures

### LLMHighLatency
1. Check GPU utilization
2. Check batch queue depth
3. Consider scaling up

### LLMPodRestarting
1. Check pod logs
2. Check OOM kills
3. Check GPU errors
```

---

## Validation Checklist

- [ ] PrometheusRules created
- [ ] Alerts visible in Prometheus UI
- [ ] Alert definitions documented
- [ ] Severity levels appropriate

---

## Next Steps

Proceed to **Prompt 16: Create Load Testing Suite**
