# Prompt 06: Install GPU Operator and Cluster Components

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. The infrastructure is now deployed and the cluster is accessible.

**Previous Work Completed:**
- Prompts 01-04: Infrastructure configuration
- Prompt 05: AWS infrastructure deployed, cluster accessible

**Current State:**
- EKS cluster running with 1 system node
- GPU node group exists but scaled to zero
- kubectl configured and connected

**Files to Reference:**
- `docs/deployed-resources.md` - Current deployment state
- `docs/02-model-selection.md` - GPU requirements

## Objectives

1. Install NVIDIA GPU Operator
2. Configure DCGM Exporter for GPU metrics
3. Create application namespaces
4. Install Vertical Pod Autoscaler (VPA)
5. Verify GPU node scheduling readiness

## Prerequisites

- Prompt 05 completed successfully
- kubectl connected to cluster
- At least 1 system node running

## Actions

### Step 1: Create Application Namespaces

Create `kubernetes/base/namespace.yaml`:

```yaml
# =============================================================================
# Kubernetes Namespaces
# =============================================================================
# Namespaces for LLM serving and monitoring components
# =============================================================================

---
apiVersion: v1
kind: Namespace
metadata:
  name: llm-serving
  labels:
    name: llm-serving
    purpose: llm-inference
    istio-injection: disabled

---
apiVersion: v1
kind: Namespace
metadata:
  name: monitoring
  labels:
    name: monitoring
    purpose: observability

---
apiVersion: v1
kind: Namespace
metadata:
  name: gpu-operator
  labels:
    name: gpu-operator
    purpose: nvidia-gpu-management
```

Apply namespaces:

```bash
kubectl apply -f kubernetes/base/namespace.yaml

# Verify namespaces
kubectl get namespaces
```

**Expected Output:**
```
NAME              STATUS   AGE
default           Active   Xh
gpu-operator      Active   Xs
kube-node-lease   Active   Xh
kube-public       Active   Xh
kube-system       Active   Xh
llm-serving       Active   Xs
monitoring        Active   Xs
```

---

### Step 2: Create GPU Operator Values File

Create `kubernetes/gpu-operator/values.yaml`:

```yaml
# =============================================================================
# NVIDIA GPU Operator Helm Values
# =============================================================================
# Configuration for GPU management on EKS
# =============================================================================

# Operator configuration
operator:
  defaultRuntime: containerd

# Driver configuration
# Note: EKS GPU AMI includes pre-installed drivers
driver:
  enabled: false  # Drivers pre-installed on EKS GPU AMI

# Toolkit configuration
toolkit:
  enabled: true
  version: v1.14.3-ubuntu20.04

# Device plugin for GPU scheduling
devicePlugin:
  enabled: true
  config:
    name: device-plugin-config
    default: any

# DCGM Exporter for GPU metrics (Prometheus)
dcgmExporter:
  enabled: true
  serviceMonitor:
    enabled: true
    interval: 15s
    honorLabels: true
    additionalLabels:
      release: prometheus

# GPU Feature Discovery
gfd:
  enabled: true

# MIG (Multi-Instance GPU) Manager - not needed for A10G
migManager:
  enabled: false

# Node Feature Discovery
nfd:
  enabled: true

# Validator
validator:
  driver:
    env:
      - name: DISABLE_DEV_CHAR_SYMLINK_CREATION
        value: "true"

# MPS (Multi-Process Service) - optional for sharing GPU
mps:
  enabled: false

# Sandbox workloads
sandboxWorkloads:
  enabled: false

# vGPU Manager - not needed
vgpuManager:
  enabled: false

# vGPU Device Manager - not needed
vgpuDeviceManager:
  enabled: false
```

---

### Step 3: Install NVIDIA GPU Operator

Install the GPU Operator using Helm:

```bash
# Add NVIDIA Helm repository
helm repo add nvidia https://helm.ngc.nvidia.com/nvidia
helm repo update

# Install GPU Operator
helm install gpu-operator nvidia/gpu-operator \
  --namespace gpu-operator \
  --create-namespace \
  -f kubernetes/gpu-operator/values.yaml \
  --wait \
  --timeout 10m

# Check installation status
helm status gpu-operator -n gpu-operator
```

**Verify Installation:**
```bash
# Check GPU Operator pods
kubectl get pods -n gpu-operator

# Wait for all pods to be ready
kubectl wait --for=condition=ready pods --all -n gpu-operator --timeout=300s

# Check GPU Operator logs
kubectl logs -n gpu-operator -l app=gpu-operator --tail=50
```

**Expected Output (pods):**
```
NAME                                                          READY   STATUS    RESTARTS   AGE
gpu-operator-XXXXX                                            1/1     Running   0          Xm
gpu-feature-discovery-XXXXX                                   1/1     Running   0          Xm
nvidia-container-toolkit-daemonset-XXXXX                      1/1     Running   0          Xm
nvidia-dcgm-exporter-XXXXX                                    1/1     Running   0          Xm
nvidia-device-plugin-daemonset-XXXXX                          1/1     Running   0          Xm
```

Note: Some pods won't run until GPU nodes are available.

---

### Step 4: Install Vertical Pod Autoscaler (VPA)

VPA helps optimize resource requests based on actual usage.

```bash
# Clone VPA repository for installation
git clone https://github.com/kubernetes/autoscaler.git /tmp/autoscaler
cd /tmp/autoscaler/vertical-pod-autoscaler

# Install VPA components
./hack/vpa-up.sh

# Return to project directory
cd -

# Verify VPA installation
kubectl get pods -n kube-system | grep vpa
```

**Alternative: Install VPA via Helm:**
```bash
helm repo add fairwinds-stable https://charts.fairwinds.com/stable
helm repo update

helm install vpa fairwinds-stable/vpa \
  --namespace kube-system \
  --set recommender.enabled=true \
  --set updater.enabled=true \
  --set admissionController.enabled=true
```

**Verify VPA:**
```bash
kubectl get pods -n kube-system -l app=vpa-recommender
kubectl get pods -n kube-system -l app=vpa-updater
kubectl get pods -n kube-system -l app=vpa-admission-controller
```

---

### Step 5: Create GPU Test Pod (Validation)

Create `kubernetes/gpu-operator/gpu-test-pod.yaml`:

```yaml
# =============================================================================
# GPU Test Pod
# =============================================================================
# Used to verify GPU scheduling works correctly
# Run this only when GPU nodes are available
# =============================================================================

apiVersion: v1
kind: Pod
metadata:
  name: gpu-test
  namespace: llm-serving
spec:
  restartPolicy: OnFailure
  tolerations:
    - key: "nvidia.com/gpu"
      operator: "Exists"
      effect: "NoSchedule"
  containers:
    - name: cuda-test
      image: nvidia/cuda:12.2.0-base-ubuntu22.04
      command: ["nvidia-smi"]
      resources:
        limits:
          nvidia.com/gpu: 1
```

**Note:** Do not apply this yet. It will be used to validate GPU scheduling when a GPU node is available.

---

### Step 6: Create Resource Quotas

Create `kubernetes/base/resource-quotas.yaml`:

```yaml
# =============================================================================
# Resource Quotas
# =============================================================================
# Prevents resource exhaustion in namespaces
# =============================================================================

---
apiVersion: v1
kind: ResourceQuota
metadata:
  name: llm-serving-quota
  namespace: llm-serving
spec:
  hard:
    requests.cpu: "8"
    requests.memory: "32Gi"
    limits.cpu: "16"
    limits.memory: "64Gi"
    requests.nvidia.com/gpu: "2"
    limits.nvidia.com/gpu: "2"
    pods: "20"
    services: "10"
    persistentvolumeclaims: "5"

---
apiVersion: v1
kind: ResourceQuota
metadata:
  name: monitoring-quota
  namespace: monitoring
spec:
  hard:
    requests.cpu: "4"
    requests.memory: "16Gi"
    limits.cpu: "8"
    limits.memory: "32Gi"
    pods: "30"
    services: "15"
    persistentvolumeclaims: "10"
```

Apply resource quotas:

```bash
kubectl apply -f kubernetes/base/resource-quotas.yaml

# Verify quotas
kubectl describe resourcequota -n llm-serving
kubectl describe resourcequota -n monitoring
```

---

### Step 7: Create Limit Ranges

Create `kubernetes/base/limit-ranges.yaml`:

```yaml
# =============================================================================
# Limit Ranges
# =============================================================================
# Default resource limits for pods without explicit resource requests
# =============================================================================

---
apiVersion: v1
kind: LimitRange
metadata:
  name: llm-serving-limits
  namespace: llm-serving
spec:
  limits:
    - default:
        cpu: "500m"
        memory: "512Mi"
      defaultRequest:
        cpu: "100m"
        memory: "128Mi"
      type: Container
    - max:
        storage: "100Gi"
      type: PersistentVolumeClaim

---
apiVersion: v1
kind: LimitRange
metadata:
  name: monitoring-limits
  namespace: monitoring
spec:
  limits:
    - default:
        cpu: "500m"
        memory: "512Mi"
      defaultRequest:
        cpu: "100m"
        memory: "128Mi"
      type: Container
```

Apply limit ranges:

```bash
kubectl apply -f kubernetes/base/limit-ranges.yaml

# Verify limits
kubectl describe limitrange -n llm-serving
kubectl describe limitrange -n monitoring
```

---

### Step 8: Create Pod Priority Classes

Create `kubernetes/base/priority-classes.yaml`:

```yaml
# =============================================================================
# Pod Priority Classes
# =============================================================================
# Ensures critical workloads get scheduled first
# =============================================================================

---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: llm-critical
globalDefault: false
value: 1000000
preemptionPolicy: PreemptLowerPriority
description: "Critical priority for LLM serving pods"

---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: llm-normal
globalDefault: false
value: 100000
preemptionPolicy: PreemptLowerPriority
description: "Normal priority for LLM related pods"

---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: monitoring-high
globalDefault: false
value: 500000
preemptionPolicy: PreemptLowerPriority
description: "High priority for monitoring pods"
```

Apply priority classes:

```bash
kubectl apply -f kubernetes/base/priority-classes.yaml

# Verify priority classes
kubectl get priorityclasses
```

---

### Step 9: Verify Complete Setup

Create and run verification script:

```bash
# Create verification script
cat << 'EOF' > scripts/verify-gpu-setup.sh
#!/bin/bash

echo "=============================================="
echo "GPU Operator and Cluster Components Verification"
echo "=============================================="
echo ""

# Check namespaces
echo "1. Checking namespaces..."
for ns in llm-serving monitoring gpu-operator; do
    if kubectl get namespace $ns &> /dev/null; then
        echo "   ✓ Namespace $ns exists"
    else
        echo "   ✗ Namespace $ns missing"
    fi
done

# Check GPU Operator
echo ""
echo "2. Checking GPU Operator..."
OPERATOR_PODS=$(kubectl get pods -n gpu-operator --no-headers 2>/dev/null | wc -l)
RUNNING_PODS=$(kubectl get pods -n gpu-operator --no-headers 2>/dev/null | grep -c "Running")
echo "   GPU Operator pods: $RUNNING_PODS/$OPERATOR_PODS running"

# Check DCGM Exporter
echo ""
echo "3. Checking DCGM Exporter..."
if kubectl get daemonset -n gpu-operator nvidia-dcgm-exporter &> /dev/null; then
    echo "   ✓ DCGM Exporter DaemonSet exists"
else
    echo "   ⚠ DCGM Exporter DaemonSet not found (will run when GPU nodes available)"
fi

# Check VPA
echo ""
echo "4. Checking VPA..."
VPA_PODS=$(kubectl get pods -n kube-system -l app.kubernetes.io/name=vpa --no-headers 2>/dev/null | wc -l)
if [ "$VPA_PODS" -gt 0 ]; then
    echo "   ✓ VPA pods found: $VPA_PODS"
else
    echo "   ⚠ VPA pods not found"
fi

# Check resource quotas
echo ""
echo "5. Checking resource quotas..."
kubectl get resourcequota -n llm-serving --no-headers 2>/dev/null && echo "   ✓ llm-serving quota exists" || echo "   ✗ llm-serving quota missing"
kubectl get resourcequota -n monitoring --no-headers 2>/dev/null && echo "   ✓ monitoring quota exists" || echo "   ✗ monitoring quota missing"

# Check priority classes
echo ""
echo "6. Checking priority classes..."
for pc in llm-critical llm-normal monitoring-high; do
    if kubectl get priorityclass $pc &> /dev/null; then
        echo "   ✓ PriorityClass $pc exists"
    else
        echo "   ✗ PriorityClass $pc missing"
    fi
done

# Check GPU nodes
echo ""
echo "7. Checking GPU nodes..."
GPU_NODES=$(kubectl get nodes -l nvidia.com/gpu.present=true --no-headers 2>/dev/null | wc -l)
echo "   GPU nodes available: $GPU_NODES"
if [ "$GPU_NODES" -eq 0 ]; then
    echo "   ℹ GPU nodes will be provisioned when LLM pods are scheduled"
fi

# Check GPU resources
echo ""
echo "8. Checking allocatable GPU resources..."
kubectl get nodes -o json | jq -r '.items[] | select(.status.allocatable["nvidia.com/gpu"] != null) | "\(.metadata.name): \(.status.allocatable["nvidia.com/gpu"]) GPUs"' 2>/dev/null || echo "   No GPU nodes currently available"

echo ""
echo "=============================================="
echo "Setup verification complete!"
echo "=============================================="
EOF

chmod +x scripts/verify-gpu-setup.sh
./scripts/verify-gpu-setup.sh
```

---

### Step 10: Update Documentation

Update `docs/deployment-log.md`:

```markdown
## Prompt 06: Install GPU Operator and Cluster Components

**Date:** [CURRENT TIMESTAMP]
**Status:** Completed

### Components Installed

#### Namespaces
- llm-serving: For LLM inference workloads
- monitoring: For Prometheus/Grafana
- gpu-operator: For NVIDIA GPU management

#### NVIDIA GPU Operator
- Version: Latest (nvidia/gpu-operator)
- Status: Installed
- Components:
  - Device Plugin: Enabled
  - DCGM Exporter: Enabled
  - GPU Feature Discovery: Enabled
  - Container Toolkit: Enabled
  - Driver: Disabled (EKS AMI has pre-installed drivers)

#### Vertical Pod Autoscaler (VPA)
- Recommender: Enabled
- Updater: Enabled
- Admission Controller: Enabled

#### Resource Management
- Resource Quotas: Created for llm-serving and monitoring
- Limit Ranges: Created for llm-serving and monitoring
- Priority Classes: llm-critical, llm-normal, monitoring-high

### Kubernetes Files Created
- `kubernetes/base/namespace.yaml`
- `kubernetes/base/resource-quotas.yaml`
- `kubernetes/base/limit-ranges.yaml`
- `kubernetes/base/priority-classes.yaml`
- `kubernetes/gpu-operator/values.yaml`
- `kubernetes/gpu-operator/gpu-test-pod.yaml`

### Scripts Created
- `scripts/verify-gpu-setup.sh`

### Verification Results
```
✓ All namespaces created
✓ GPU Operator installed
✓ VPA installed
✓ Resource quotas applied
✓ Priority classes created
```

### Notes
- GPU nodes will be provisioned automatically when LLM pods request GPU resources
- DCGM Exporter will start reporting metrics once GPU nodes are available
```

---

## Validation Checklist

After completing this prompt, verify:

- [ ] Namespaces created: llm-serving, monitoring, gpu-operator
- [ ] GPU Operator installed and pods running
- [ ] DCGM Exporter DaemonSet exists
- [ ] VPA components installed
- [ ] Resource quotas applied to namespaces
- [ ] Limit ranges applied to namespaces
- [ ] Priority classes created
- [ ] `scripts/verify-gpu-setup.sh` passes all checks

### Verification Commands

```bash
# Check all namespaces
kubectl get ns

# Check GPU Operator
kubectl get pods -n gpu-operator
helm status gpu-operator -n gpu-operator

# Check VPA
kubectl get pods -n kube-system | grep vpa

# Check quotas and limits
kubectl describe resourcequota -n llm-serving
kubectl describe limitrange -n llm-serving

# Run verification script
./scripts/verify-gpu-setup.sh
```

---

## Deliverables

| File | Purpose | Status |
|------|---------|--------|
| `kubernetes/base/namespace.yaml` | Namespace definitions | Created |
| `kubernetes/base/resource-quotas.yaml` | Resource quotas | Created |
| `kubernetes/base/limit-ranges.yaml` | Default resource limits | Created |
| `kubernetes/base/priority-classes.yaml` | Pod priority classes | Created |
| `kubernetes/gpu-operator/values.yaml` | GPU Operator configuration | Created |
| `kubernetes/gpu-operator/gpu-test-pod.yaml` | GPU validation pod | Created |
| `scripts/verify-gpu-setup.sh` | Setup verification script | Created |

---

## Important Notes

### GPU Node Provisioning

GPU nodes are NOT running yet (scaled to zero for cost). They will be automatically provisioned when:
1. A pod requesting `nvidia.com/gpu` resources is scheduled
2. The Cluster Autoscaler detects pending pods and scales up the GPU node group

### Cost Implications

- Current cost: ~$0.19/hour (no GPU)
- With GPU node: ~$0.69/hour (Spot) or ~$1.19/hour (On-Demand)
- GPU nodes will scale to zero after ~10 minutes of inactivity

---

## Next Steps

Proceed to **Prompt 07: Create Docker Images for LLM Server and Gateway**

The next prompt will:
1. Create Dockerfile for vLLM server
2. Create Dockerfile for API Gateway (FastAPI)
3. Create FastAPI application code
4. Implement security scanning with Trivy
