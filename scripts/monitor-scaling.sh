#!/bin/bash
# Real-time Scaling Monitor
# Run this in a separate terminal while load testing

NAMESPACE="${NAMESPACE:-llm-serving}"
REFRESH="${REFRESH:-5}"

clear
echo "=============================================="
echo "Autoscaling Monitor (Refresh: ${REFRESH}s)"
echo "Press Ctrl+C to exit"
echo "=============================================="

while true; do
    clear
    echo "=============================================="
    echo "Autoscaling Monitor - $(date)"
    echo "=============================================="
    echo ""

    echo "=== HPA Status ==="
    kubectl get hpa -n "$NAMESPACE" 2>/dev/null || echo "No HPA found"
    echo ""

    echo "=== Pods ==="
    kubectl get pods -n "$NAMESPACE" -o wide 2>/dev/null || echo "No pods found"
    echo ""

    echo "=== GPU Nodes ==="
    kubectl get nodes -l node.kubernetes.io/purpose=gpu -o wide 2>/dev/null || echo "No GPU nodes"
    echo ""

    echo "=== Recent Scaling Events ==="
    kubectl get events -n "$NAMESPACE" --sort-by='.lastTimestamp' 2>/dev/null | grep -E "(Scaled|SuccessfulRescale|ScalingReplicaSet)" | tail -5 || echo "No scaling events"
    echo ""

    echo "=== Resource Usage ==="
    kubectl top pods -n "$NAMESPACE" 2>/dev/null || echo "Metrics not available"
    echo ""

    sleep "$REFRESH"
done
