# Prompt 11: Create Helm Chart for Complete Deployment

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. All Kubernetes manifests are created.

**Previous Work Completed:**
- Prompts 01-09: Infrastructure, images, and manifests
- Prompt 10: Ingress configuration

## Objectives

1. Create Helm chart structure
2. Template all Kubernetes resources
3. Create values files for different environments
4. Test Helm chart rendering
5. Document chart usage

## Actions

### Step 1: Create Helm Chart Structure

```bash
mkdir -p helm/llm-api/templates
```

Create `helm/llm-api/Chart.yaml`:

```yaml
apiVersion: v2
name: llm-api
description: Autoscaling LLM API on Kubernetes with GPU support
type: application
version: 0.1.0
appVersion: "1.0.0"
keywords:
  - llm
  - vllm
  - gpu
  - inference
  - kubernetes
maintainers:
  - name: Student
    email: student@example.com
```

### Step 2: Create Values File

Create `helm/llm-api/values.yaml`:

```yaml
# Default values for llm-api

# Global settings
global:
  namespace: llm-serving

# Image configuration
images:
  llmServer:
    repository: ""  # Set via --set or values file
    tag: "latest"
    pullPolicy: Always
  apiGateway:
    repository: ""  # Set via --set or values file
    tag: "latest"
    pullPolicy: Always

# vLLM Server configuration
llmServer:
  enabled: true
  replicas: 1

  model:
    name: "mistralai/Mistral-7B-Instruct-v0.2"
    quantization: "bitsandbytes"
    maxModelLen: "4096"
    gpuMemoryUtilization: "0.9"
    maxNumBatchedTokens: "8192"
    maxNumSeqs: "64"

  resources:
    requests:
      memory: "16Gi"
      cpu: "2"
      nvidia.com/gpu: 1
    limits:
      memory: "24Gi"
      cpu: "4"
      nvidia.com/gpu: 1

  nodeSelector:
    node.kubernetes.io/purpose: gpu

  tolerations:
    - key: "nvidia.com/gpu"
      operator: "Exists"
      effect: "NoSchedule"

  hpa:
    enabled: true
    minReplicas: 1
    maxReplicas: 2
    targetCPUUtilization: 70

  pdb:
    enabled: true
    minAvailable: 1

# API Gateway configuration
apiGateway:
  enabled: true
  replicas: 2

  resources:
    requests:
      memory: "256Mi"
      cpu: "100m"
    limits:
      memory: "512Mi"
      cpu: "500m"

  hpa:
    enabled: true
    minReplicas: 2
    maxReplicas: 5
    targetCPUUtilization: 70

# Ingress configuration
ingress:
  enabled: true
  className: alb
  host: "llm-api.enjimenez.com"
  annotations:
    kubernetes.io/ingress.class: alb
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/ssl-redirect: "443"
  tls:
    enabled: true
    certificateArn: ""  # Set via --set

# Monitoring
monitoring:
  enabled: true
  serviceMonitor:
    enabled: true
    interval: 15s

# Secrets
secrets:
  hfToken:
    create: false
    existingSecret: "hf-token"
```

### Step 3: Create Helm Templates

Create `helm/llm-api/templates/_helpers.tpl`:

```yaml
{{/*
Common labels
*/}}
{{- define "llm-api.labels" -}}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
vLLM Server labels
*/}}
{{- define "llm-api.llmServer.labels" -}}
{{ include "llm-api.labels" . }}
app: vllm-server
component: inference
{{- end }}

{{/*
API Gateway labels
*/}}
{{- define "llm-api.apiGateway.labels" -}}
{{ include "llm-api.labels" . }}
app: api-gateway
component: gateway
{{- end }}
```

Create `helm/llm-api/templates/namespace.yaml`:

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: {{ .Values.global.namespace }}
  labels:
    {{- include "llm-api.labels" . | nindent 4 }}
```

Create `helm/llm-api/templates/configmap.yaml`:

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: llm-config
  namespace: {{ .Values.global.namespace }}
data:
  MODEL_NAME: {{ .Values.llmServer.model.name | quote }}
  QUANTIZATION: {{ .Values.llmServer.model.quantization | quote }}
  MAX_MODEL_LEN: {{ .Values.llmServer.model.maxModelLen | quote }}
  GPU_MEMORY_UTILIZATION: {{ .Values.llmServer.model.gpuMemoryUtilization | quote }}
  MAX_NUM_BATCHED_TOKENS: {{ .Values.llmServer.model.maxNumBatchedTokens | quote }}
  MAX_NUM_SEQS: {{ .Values.llmServer.model.maxNumSeqs | quote }}
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: api-gateway-config
  namespace: {{ .Values.global.namespace }}
data:
  VLLM_HOST: "vllm-server"
  VLLM_PORT: "8000"
  LOG_LEVEL: "INFO"
```

Create `helm/llm-api/templates/llm-deployment.yaml`:

```yaml
{{- if .Values.llmServer.enabled }}
apiVersion: apps/v1
kind: Deployment
metadata:
  name: vllm-server
  namespace: {{ .Values.global.namespace }}
  labels:
    {{- include "llm-api.llmServer.labels" . | nindent 4 }}
spec:
  replicas: {{ .Values.llmServer.replicas }}
  selector:
    matchLabels:
      app: vllm-server
  template:
    metadata:
      labels:
        {{- include "llm-api.llmServer.labels" . | nindent 8 }}
    spec:
      priorityClassName: llm-critical
      tolerations:
        {{- toYaml .Values.llmServer.tolerations | nindent 8 }}
      nodeSelector:
        {{- toYaml .Values.llmServer.nodeSelector | nindent 8 }}
      containers:
        - name: vllm
          image: "{{ .Values.images.llmServer.repository }}:{{ .Values.images.llmServer.tag }}"
          imagePullPolicy: {{ .Values.images.llmServer.pullPolicy }}
          ports:
            - containerPort: 8000
          envFrom:
            - configMapRef:
                name: llm-config
          env:
            - name: HF_TOKEN
              valueFrom:
                secretKeyRef:
                  name: {{ .Values.secrets.hfToken.existingSecret }}
                  key: token
                  optional: true
          resources:
            {{- toYaml .Values.llmServer.resources | nindent 12 }}
          livenessProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 120
            periodSeconds: 30
          readinessProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 60
            periodSeconds: 10
          startupProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 30
            periodSeconds: 10
            failureThreshold: 30
          volumeMounts:
            - name: model-cache
              mountPath: /root/.cache/huggingface
            - name: shm
              mountPath: /dev/shm
      volumes:
        - name: model-cache
          emptyDir:
            sizeLimit: 50Gi
        - name: shm
          emptyDir:
            medium: Memory
            sizeLimit: 8Gi
{{- end }}
```

Create `helm/llm-api/templates/llm-service.yaml`:

```yaml
{{- if .Values.llmServer.enabled }}
apiVersion: v1
kind: Service
metadata:
  name: vllm-server
  namespace: {{ .Values.global.namespace }}
  labels:
    {{- include "llm-api.llmServer.labels" . | nindent 4 }}
spec:
  type: ClusterIP
  selector:
    app: vllm-server
  ports:
    - port: 8000
      targetPort: 8000
{{- end }}
```

Create `helm/llm-api/templates/gateway-deployment.yaml`:

```yaml
{{- if .Values.apiGateway.enabled }}
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-gateway
  namespace: {{ .Values.global.namespace }}
  labels:
    {{- include "llm-api.apiGateway.labels" . | nindent 4 }}
spec:
  replicas: {{ .Values.apiGateway.replicas }}
  selector:
    matchLabels:
      app: api-gateway
  template:
    metadata:
      labels:
        {{- include "llm-api.apiGateway.labels" . | nindent 8 }}
    spec:
      priorityClassName: llm-normal
      containers:
        - name: gateway
          image: "{{ .Values.images.apiGateway.repository }}:{{ .Values.images.apiGateway.tag }}"
          imagePullPolicy: {{ .Values.images.apiGateway.pullPolicy }}
          ports:
            - containerPort: 8080
          envFrom:
            - configMapRef:
                name: api-gateway-config
          resources:
            {{- toYaml .Values.apiGateway.resources | nindent 12 }}
          livenessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 10
            periodSeconds: 15
          readinessProbe:
            httpGet:
              path: /ready
              port: 8080
            initialDelaySeconds: 5
            periodSeconds: 5
{{- end }}
```

Create `helm/llm-api/templates/gateway-service.yaml`:

```yaml
{{- if .Values.apiGateway.enabled }}
apiVersion: v1
kind: Service
metadata:
  name: api-gateway
  namespace: {{ .Values.global.namespace }}
  labels:
    {{- include "llm-api.apiGateway.labels" . | nindent 4 }}
spec:
  type: ClusterIP
  selector:
    app: api-gateway
  ports:
    - port: 80
      targetPort: 8080
{{- end }}
```

Create `helm/llm-api/templates/ingress.yaml`:

```yaml
{{- if .Values.ingress.enabled }}
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: llm-api-ingress
  namespace: {{ .Values.global.namespace }}
  annotations:
    {{- toYaml .Values.ingress.annotations | nindent 4 }}
    {{- if .Values.ingress.tls.enabled }}
    alb.ingress.kubernetes.io/certificate-arn: {{ .Values.ingress.tls.certificateArn }}
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTP": 80}, {"HTTPS": 443}]'
    {{- end }}
    alb.ingress.kubernetes.io/healthcheck-path: /health
    external-dns.alpha.kubernetes.io/hostname: {{ .Values.ingress.host }}
spec:
  ingressClassName: {{ .Values.ingress.className }}
  rules:
    - host: {{ .Values.ingress.host }}
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: api-gateway
                port:
                  number: 80
{{- end }}
```

Create `helm/llm-api/templates/hpa.yaml`:

```yaml
{{- if .Values.llmServer.hpa.enabled }}
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: vllm-server-hpa
  namespace: {{ .Values.global.namespace }}
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: vllm-server
  minReplicas: {{ .Values.llmServer.hpa.minReplicas }}
  maxReplicas: {{ .Values.llmServer.hpa.maxReplicas }}
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: {{ .Values.llmServer.hpa.targetCPUUtilization }}
{{- end }}
---
{{- if .Values.apiGateway.hpa.enabled }}
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: api-gateway-hpa
  namespace: {{ .Values.global.namespace }}
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: api-gateway
  minReplicas: {{ .Values.apiGateway.hpa.minReplicas }}
  maxReplicas: {{ .Values.apiGateway.hpa.maxReplicas }}
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: {{ .Values.apiGateway.hpa.targetCPUUtilization }}
{{- end }}
```

### Step 4: Create Dev Values File

Create `helm/llm-api/values-dev.yaml`:

```yaml
# Development environment values

images:
  llmServer:
    repository: "${ECR_REGISTRY}/llm-eks-dev/llm-server"
    tag: "latest"
  apiGateway:
    repository: "${ECR_REGISTRY}/llm-eks-dev/api-gateway"
    tag: "latest"

llmServer:
  replicas: 1
  hpa:
    minReplicas: 1
    maxReplicas: 1

apiGateway:
  replicas: 1
  hpa:
    minReplicas: 1
    maxReplicas: 2

ingress:
  host: "llm-api.enjimenez.com"
  tls:
    certificateArn: "${ACM_CERTIFICATE_ARN}"
```

### Step 5: Validate Helm Chart

```bash
# Lint the chart
helm lint helm/llm-api

# Template with dry-run
helm template llm-api helm/llm-api -f helm/llm-api/values-dev.yaml

# Verify output
helm template llm-api helm/llm-api -f helm/llm-api/values-dev.yaml | kubectl apply --dry-run=client -f -
```

---

## Validation Checklist

- [ ] `helm/llm-api/Chart.yaml` exists
- [ ] `helm/llm-api/values.yaml` exists
- [ ] All templates created in `helm/llm-api/templates/`
- [ ] `helm lint` passes
- [ ] `helm template` produces valid YAML

---

## Next Steps

Proceed to **Prompt 12: Deploy LLM Application to EKS**
