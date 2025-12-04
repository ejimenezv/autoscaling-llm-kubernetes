# Prompt 14: Setup Monitoring Stack (Prometheus & Grafana)

## Context

The LLM API is deployed and functional. Now we need observability.

**Previous Work:** API validated (Prompt 13)

## Objectives

1. Deploy kube-prometheus-stack
2. Configure ServiceMonitors for LLM metrics
3. Import GPU dashboards
4. Set up Grafana access
5. Verify metrics collection

## Actions

### Step 1: Create Prometheus Values

Create `kubernetes/monitoring/prometheus-values.yaml`:

```yaml
# Prometheus Stack Values for LLM Monitoring

prometheus:
  prometheusSpec:
    retention: 7d
    storageSpec:
      volumeClaimTemplate:
        spec:
          accessModes: ["ReadWriteOnce"]
          resources:
            requests:
              storage: 10Gi
    serviceMonitorSelector: {}
    serviceMonitorNamespaceSelector: {}

grafana:
  enabled: true
  adminPassword: "admin"  # Change in production
  ingress:
    enabled: true
    annotations:
      kubernetes.io/ingress.class: alb
      alb.ingress.kubernetes.io/scheme: internet-facing
      alb.ingress.kubernetes.io/target-type: ip
      external-dns.alpha.kubernetes.io/hostname: grafana.enjimenez.com
    hosts:
      - grafana.enjimenez.com

alertmanager:
  enabled: true

nodeExporter:
  enabled: true

kubeStateMetrics:
  enabled: true
```

### Step 2: Install Prometheus Stack

```bash
# Add Helm repo
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

# Install kube-prometheus-stack
helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
    --namespace monitoring \
    --create-namespace \
    -f kubernetes/monitoring/prometheus-values.yaml \
    --wait \
    --timeout 10m

# Verify installation
kubectl get pods -n monitoring
```

### Step 3: Create ServiceMonitor for LLM

Create `kubernetes/monitoring/servicemonitor.yaml`:

```yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: vllm-server
  namespace: monitoring
  labels:
    release: prometheus
spec:
  selector:
    matchLabels:
      app: vllm-server
  namespaceSelector:
    matchNames:
      - llm-serving
  endpoints:
    - port: http
      path: /metrics
      interval: 15s
---
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: api-gateway
  namespace: monitoring
  labels:
    release: prometheus
spec:
  selector:
    matchLabels:
      app: api-gateway
  namespaceSelector:
    matchNames:
      - llm-serving
  endpoints:
    - port: http
      path: /metrics
      interval: 15s
```

Apply:
```bash
kubectl apply -f kubernetes/monitoring/servicemonitor.yaml
```

### Step 4: Access Grafana

```bash
# Port-forward to Grafana
kubectl port-forward svc/prometheus-grafana 3000:80 -n monitoring

# Access at http://localhost:3000
# Default credentials: admin / admin (or as set in values)
```

### Step 5: Import GPU Dashboard

Create `kubernetes/monitoring/grafana-dashboards/gpu-metrics.json` and import via Grafana UI:
- Dashboard ID: 12239 (NVIDIA DCGM Exporter)
- Or import custom dashboard for vLLM metrics

### Step 6: Verify Metrics

```bash
# Check Prometheus targets
kubectl port-forward svc/prometheus-kube-prometheus-prometheus 9090:9090 -n monitoring
# Access http://localhost:9090/targets

# Check if vLLM metrics are being scraped
curl -s http://localhost:9090/api/v1/query?query=up | jq '.data.result[] | select(.metric.job | contains("vllm"))'
```

---

## Validation Checklist

- [ ] Prometheus stack deployed
- [ ] Grafana accessible
- [ ] ServiceMonitors created
- [ ] vLLM metrics being scraped
- [ ] GPU metrics visible (when GPU nodes running)
- [ ] API Gateway metrics visible

---

## Next Steps

Proceed to **Prompt 15: Configure Alerting Rules**
