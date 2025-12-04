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
