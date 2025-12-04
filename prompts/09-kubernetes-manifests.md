# Prompt 09: Create Kubernetes Manifests for LLM Deployment

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. Docker images are now in ECR.

**Previous Work Completed:**
- Prompts 01-07: Infrastructure and Docker images
- Prompt 08: Images pushed to ECR

**Files to Reference:**
- `.env.ecr` - ECR repository URLs
- `kubernetes/base/configmaps.yaml` - Configuration
- `docs/02-model-selection.md` - Resource requirements

## Objectives

1. Create vLLM server deployment manifest
2. Create vLLM service manifest
3. Create API Gateway deployment and service
4. Configure HPA for autoscaling
5. Create Pod Disruption Budget

## Prerequisites

- Prompt 08 completed successfully
- Images available in ECR
- Namespaces created (llm-serving)

## Actions

### Step 1: Create vLLM Server Deployment

Create `kubernetes/llm/deployment.yaml`:

```yaml
# =============================================================================
# vLLM Server Deployment
# =============================================================================
# Deploys the vLLM inference server with GPU support
# =============================================================================

apiVersion: apps/v1
kind: Deployment
metadata:
  name: vllm-server
  namespace: llm-serving
  labels:
    app: vllm-server
    component: inference
spec:
  replicas: 1
  selector:
    matchLabels:
      app: vllm-server
  template:
    metadata:
      labels:
        app: vllm-server
        component: inference
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/port: "8000"
        prometheus.io/path: "/metrics"
    spec:
      # Priority class for LLM workloads
      priorityClassName: llm-critical

      # Service account (for any AWS integrations)
      serviceAccountName: default

      # Tolerations for GPU nodes
      tolerations:
        - key: "nvidia.com/gpu"
          operator: "Exists"
          effect: "NoSchedule"

      # Node selector for GPU nodes
      nodeSelector:
        node.kubernetes.io/purpose: gpu

      # Anti-affinity to spread pods across nodes
      affinity:
        podAntiAffinity:
          preferredDuringSchedulingIgnoredDuringExecution:
            - weight: 100
              podAffinityTerm:
                labelSelector:
                  matchLabels:
                    app: vllm-server
                topologyKey: kubernetes.io/hostname

      # Init container to check GPU availability
      initContainers:
        - name: check-gpu
          image: nvidia/cuda:12.2.0-base-ubuntu22.04
          command: ["nvidia-smi"]
          resources:
            limits:
              nvidia.com/gpu: 1

      containers:
        - name: vllm
          # UPDATE THIS with your ECR URL
          image: "${ECR_REGISTRY}/llm-eks-dev/llm-server:latest"
          imagePullPolicy: Always

          ports:
            - name: http
              containerPort: 8000
              protocol: TCP

          # Environment variables from ConfigMap
          envFrom:
            - configMapRef:
                name: llm-config

          # HuggingFace token from secret
          env:
            - name: HF_TOKEN
              valueFrom:
                secretKeyRef:
                  name: hf-token
                  key: token
                  optional: true

          # Resource requirements for GPU
          resources:
            requests:
              memory: "16Gi"
              cpu: "2"
              nvidia.com/gpu: 1
            limits:
              memory: "24Gi"
              cpu: "4"
              nvidia.com/gpu: 1

          # Liveness probe
          livenessProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 120
            periodSeconds: 30
            timeoutSeconds: 10
            failureThreshold: 3

          # Readiness probe
          readinessProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 60
            periodSeconds: 10
            timeoutSeconds: 5
            failureThreshold: 3

          # Startup probe (model loading takes time)
          startupProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 30
            periodSeconds: 10
            timeoutSeconds: 5
            failureThreshold: 30  # Allow up to 5 minutes for startup

          # Volume mounts
          volumeMounts:
            - name: model-cache
              mountPath: /root/.cache/huggingface
            - name: shm
              mountPath: /dev/shm

      volumes:
        # Model cache volume (ephemeral)
        - name: model-cache
          emptyDir:
            sizeLimit: 50Gi
        # Shared memory for PyTorch
        - name: shm
          emptyDir:
            medium: Memory
            sizeLimit: 8Gi

      # Termination grace period
      terminationGracePeriodSeconds: 60
```

---

### Step 2: Create vLLM Service

Create `kubernetes/llm/service.yaml`:

```yaml
# =============================================================================
# vLLM Server Service
# =============================================================================
# Internal ClusterIP service for vLLM server
# =============================================================================

apiVersion: v1
kind: Service
metadata:
  name: vllm-server
  namespace: llm-serving
  labels:
    app: vllm-server
    component: inference
  annotations:
    prometheus.io/scrape: "true"
    prometheus.io/port: "8000"
spec:
  type: ClusterIP
  selector:
    app: vllm-server
  ports:
    - name: http
      port: 8000
      targetPort: 8000
      protocol: TCP
```

---

### Step 3: Create HPA for vLLM

Create `kubernetes/llm/hpa.yaml`:

```yaml
# =============================================================================
# Horizontal Pod Autoscaler for vLLM
# =============================================================================
# Scales based on GPU utilization and custom metrics
# =============================================================================

apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: vllm-server-hpa
  namespace: llm-serving
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: vllm-server

  minReplicas: 1
  maxReplicas: 2

  metrics:
    # Scale based on CPU (as proxy for load)
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70

    # Scale based on memory
    - type: Resource
      resource:
        name: memory
        target:
          type: Utilization
          averageUtilization: 80

  # Scaling behavior
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 300  # 5 minutes
      policies:
        - type: Pods
          value: 1
          periodSeconds: 300
    scaleUp:
      stabilizationWindowSeconds: 60
      policies:
        - type: Pods
          value: 1
          periodSeconds: 60
```

---

### Step 4: Create VPA for vLLM (Optional)

Create `kubernetes/llm/vpa.yaml`:

```yaml
# =============================================================================
# Vertical Pod Autoscaler for vLLM
# =============================================================================
# Recommends optimal resource requests (set to Off mode - recommend only)
# =============================================================================

apiVersion: autoscaling.k8s.io/v1
kind: VerticalPodAutoscaler
metadata:
  name: vllm-server-vpa
  namespace: llm-serving
spec:
  targetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: vllm-server

  updatePolicy:
    updateMode: "Off"  # Only recommend, don't auto-update

  resourcePolicy:
    containerPolicies:
      - containerName: vllm
        minAllowed:
          cpu: "1"
          memory: "8Gi"
        maxAllowed:
          cpu: "8"
          memory: "32Gi"
        controlledResources: ["cpu", "memory"]
```

---

### Step 5: Create Pod Disruption Budget

Create `kubernetes/llm/pdb.yaml`:

```yaml
# =============================================================================
# Pod Disruption Budget for vLLM
# =============================================================================
# Ensures minimum availability during updates/maintenance
# =============================================================================

apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: vllm-server-pdb
  namespace: llm-serving
spec:
  minAvailable: 1
  selector:
    matchLabels:
      app: vllm-server
```

---

### Step 6: Create API Gateway Deployment

Create `kubernetes/gateway/deployment.yaml`:

```yaml
# =============================================================================
# API Gateway Deployment
# =============================================================================
# Deploys the FastAPI gateway for LLM API
# =============================================================================

apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-gateway
  namespace: llm-serving
  labels:
    app: api-gateway
    component: gateway
spec:
  replicas: 2
  selector:
    matchLabels:
      app: api-gateway
  template:
    metadata:
      labels:
        app: api-gateway
        component: gateway
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/port: "8080"
        prometheus.io/path: "/metrics"
    spec:
      priorityClassName: llm-normal

      # Run on system nodes (no GPU needed)
      affinity:
        nodeAffinity:
          preferredDuringSchedulingIgnoredDuringExecution:
            - weight: 100
              preference:
                matchExpressions:
                  - key: node.kubernetes.io/purpose
                    operator: In
                    values:
                      - system

        # Spread across nodes
        podAntiAffinity:
          preferredDuringSchedulingIgnoredDuringExecution:
            - weight: 100
              podAffinityTerm:
                labelSelector:
                  matchLabels:
                    app: api-gateway
                topologyKey: kubernetes.io/hostname

      containers:
        - name: gateway
          # UPDATE THIS with your ECR URL
          image: "${ECR_REGISTRY}/llm-eks-dev/api-gateway:latest"
          imagePullPolicy: Always

          ports:
            - name: http
              containerPort: 8080
              protocol: TCP

          envFrom:
            - configMapRef:
                name: api-gateway-config

          resources:
            requests:
              memory: "256Mi"
              cpu: "100m"
            limits:
              memory: "512Mi"
              cpu: "500m"

          livenessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 10
            periodSeconds: 15
            timeoutSeconds: 5
            failureThreshold: 3

          readinessProbe:
            httpGet:
              path: /ready
              port: 8080
            initialDelaySeconds: 5
            periodSeconds: 5
            timeoutSeconds: 3
            failureThreshold: 3

      terminationGracePeriodSeconds: 30
```

---

### Step 7: Create API Gateway Service

Create `kubernetes/gateway/service.yaml`:

```yaml
# =============================================================================
# API Gateway Service
# =============================================================================
# ClusterIP service for API Gateway
# =============================================================================

apiVersion: v1
kind: Service
metadata:
  name: api-gateway
  namespace: llm-serving
  labels:
    app: api-gateway
    component: gateway
  annotations:
    prometheus.io/scrape: "true"
    prometheus.io/port: "8080"
spec:
  type: ClusterIP
  selector:
    app: api-gateway
  ports:
    - name: http
      port: 80
      targetPort: 8080
      protocol: TCP
```

---

### Step 8: Create API Gateway HPA

Create `kubernetes/gateway/hpa.yaml`:

```yaml
# =============================================================================
# Horizontal Pod Autoscaler for API Gateway
# =============================================================================

apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: api-gateway-hpa
  namespace: llm-serving
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: api-gateway

  minReplicas: 2
  maxReplicas: 5

  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70
    - type: Resource
      resource:
        name: memory
        target:
          type: Utilization
          averageUtilization: 80

  behavior:
    scaleDown:
      stabilizationWindowSeconds: 120
      policies:
        - type: Pods
          value: 1
          periodSeconds: 60
    scaleUp:
      stabilizationWindowSeconds: 30
      policies:
        - type: Pods
          value: 2
          periodSeconds: 30
```

---

### Step 9: Create HuggingFace Token Secret

Create `kubernetes/base/secrets.yaml`:

```yaml
# =============================================================================
# Secrets Template
# =============================================================================
# IMPORTANT: Do not commit actual secret values to version control
# Use kubectl to create secrets or use external secret management
# =============================================================================

# Template for HuggingFace token
# Create with: kubectl create secret generic hf-token --from-literal=token=YOUR_TOKEN -n llm-serving

---
apiVersion: v1
kind: Secret
metadata:
  name: hf-token
  namespace: llm-serving
type: Opaque
data:
  # Base64 encoded token - REPLACE or create via kubectl
  # echo -n 'your-token' | base64
  token: ""  # Placeholder - create secret manually
```

Create the secret manually:
```bash
# Create HuggingFace token secret
# Replace YOUR_HF_TOKEN with your actual token
kubectl create secret generic hf-token \
    --from-literal=token=YOUR_HF_TOKEN \
    --namespace=llm-serving \
    --dry-run=client -o yaml | kubectl apply -f -

# Verify secret exists
kubectl get secret hf-token -n llm-serving
```

---

### Step 10: Validate Manifests

Validate all manifests without applying:

```bash
# Validate LLM manifests
kubectl apply --dry-run=client -f kubernetes/llm/

# Validate Gateway manifests
kubectl apply --dry-run=client -f kubernetes/gateway/

# Validate base manifests
kubectl apply --dry-run=client -f kubernetes/base/

# Check for YAML syntax errors
for file in kubernetes/llm/*.yaml kubernetes/gateway/*.yaml; do
    echo "Validating $file..."
    kubectl apply --dry-run=client -f $file 2>&1 | head -1
done
```

---

### Step 11: Update Documentation

Update `docs/deployment-log.md`:

```markdown
## Prompt 09: Create Kubernetes Manifests for LLM Deployment

**Date:** [CURRENT TIMESTAMP]
**Status:** Completed

### Kubernetes Manifests Created

#### LLM Server (vLLM)
- `kubernetes/llm/deployment.yaml` - vLLM deployment with GPU
- `kubernetes/llm/service.yaml` - ClusterIP service
- `kubernetes/llm/hpa.yaml` - HPA for scaling
- `kubernetes/llm/vpa.yaml` - VPA for resource recommendations
- `kubernetes/llm/pdb.yaml` - Pod Disruption Budget

#### API Gateway
- `kubernetes/gateway/deployment.yaml` - FastAPI gateway
- `kubernetes/gateway/service.yaml` - ClusterIP service
- `kubernetes/gateway/hpa.yaml` - HPA for scaling

#### Base
- `kubernetes/base/secrets.yaml` - Secret templates

### Resource Configuration

| Component | CPU Request | Memory Request | GPU | Replicas |
|-----------|------------|----------------|-----|----------|
| vLLM Server | 2 | 16Gi | 1 | 1-2 |
| API Gateway | 100m | 256Mi | 0 | 2-5 |

### Validation Results
```
✓ All manifests pass dry-run validation
✓ Resource requests within quota
✓ GPU tolerations configured
✓ Health probes defined
```

### Notes
- Image URLs need to be updated with actual ECR URLs
- HuggingFace token secret needs to be created manually
```

---

## Validation Checklist

After completing this prompt, verify:

- [ ] `kubernetes/llm/deployment.yaml` exists and validates
- [ ] `kubernetes/llm/service.yaml` exists and validates
- [ ] `kubernetes/llm/hpa.yaml` exists and validates
- [ ] `kubernetes/llm/vpa.yaml` exists and validates
- [ ] `kubernetes/llm/pdb.yaml` exists and validates
- [ ] `kubernetes/gateway/deployment.yaml` exists and validates
- [ ] `kubernetes/gateway/service.yaml` exists and validates
- [ ] `kubernetes/gateway/hpa.yaml` exists and validates
- [ ] `kubernetes/base/secrets.yaml` exists
- [ ] All manifests pass `kubectl apply --dry-run=client`

### Verification Commands

```bash
# List all manifest files
ls -la kubernetes/llm/
ls -la kubernetes/gateway/
ls -la kubernetes/base/

# Validate all
kubectl apply --dry-run=client -f kubernetes/llm/
kubectl apply --dry-run=client -f kubernetes/gateway/
```

---

## Deliverables

| File | Purpose | Status |
|------|---------|--------|
| `kubernetes/llm/deployment.yaml` | vLLM deployment | Created |
| `kubernetes/llm/service.yaml` | vLLM service | Created |
| `kubernetes/llm/hpa.yaml` | vLLM HPA | Created |
| `kubernetes/llm/vpa.yaml` | vLLM VPA | Created |
| `kubernetes/llm/pdb.yaml` | Pod Disruption Budget | Created |
| `kubernetes/gateway/deployment.yaml` | Gateway deployment | Created |
| `kubernetes/gateway/service.yaml` | Gateway service | Created |
| `kubernetes/gateway/hpa.yaml` | Gateway HPA | Created |
| `kubernetes/base/secrets.yaml` | Secret templates | Created |

---

## Next Steps

Proceed to **Prompt 10: Create Ingress and Expose API**

The next prompt will:
1. Create Ingress resource for external access
2. Configure ALB annotations
3. Set up HTTPS with ACM certificate
4. Configure External DNS for automatic DNS records
