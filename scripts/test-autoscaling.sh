#!/bin/bash
# Autoscaling Validation Test
# This script runs a load test and monitors autoscaling behavior

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
RESULTS_DIR="$PROJECT_DIR/load-tests/results/autoscaling-$(date +%Y%m%d_%H%M%S)"

# Test configuration
USERS="${USERS:-30}"
SPAWN_RATE="${SPAWN_RATE:-5}"
DURATION="${DURATION:-15m}"
NAMESPACE="${NAMESPACE:-llm-serving}"

mkdir -p "$RESULTS_DIR"

echo "=============================================="
echo "Autoscaling Validation Test"
echo "=============================================="
echo "Users: $USERS"
echo "Spawn Rate: $SPAWN_RATE"
echo "Duration: $DURATION"
echo "Results: $RESULTS_DIR"
echo "=============================================="
echo ""

# Record initial state
echo "=== Initial State ===" | tee "$RESULTS_DIR/scaling-log.txt"
echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"

echo "HPA Status:" | tee -a "$RESULTS_DIR/scaling-log.txt"
kubectl get hpa -n "$NAMESPACE" 2>/dev/null | tee -a "$RESULTS_DIR/scaling-log.txt" || echo "No HPA found"
echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"

echo "Pods:" | tee -a "$RESULTS_DIR/scaling-log.txt"
kubectl get pods -n "$NAMESPACE" 2>/dev/null | tee -a "$RESULTS_DIR/scaling-log.txt" || echo "No pods found"
echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"

echo "GPU Nodes:" | tee -a "$RESULTS_DIR/scaling-log.txt"
kubectl get nodes -l node.kubernetes.io/purpose=gpu 2>/dev/null | tee -a "$RESULTS_DIR/scaling-log.txt" || echo "No GPU nodes found"
echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"

# Start load test in background using Docker
echo "Starting load test..." | tee -a "$RESULTS_DIR/scaling-log.txt"
cd "$PROJECT_DIR/load-tests"

USERS=$USERS SPAWN_RATE=$SPAWN_RATE DURATION=$DURATION docker-compose up --build -d
LOAD_START=$(date +%s)

echo "Load test started at $(date)" | tee -a "$RESULTS_DIR/scaling-log.txt"
echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"

# Calculate number of checks based on duration
DURATION_SECONDS=$(echo "$DURATION" | sed 's/m/*60/' | sed 's/s//' | bc 2>/dev/null || echo "900")
NUM_CHECKS=$((DURATION_SECONDS / 30))

# Monitor scaling every 30 seconds
for i in $(seq 1 $NUM_CHECKS); do
    sleep 30
    ELAPSED=$(($(date +%s) - LOAD_START))
    MINUTES=$((ELAPSED / 60))
    SECONDS=$((ELAPSED % 60))

    echo "=== Check $i - ${MINUTES}m${SECONDS}s elapsed ($(date)) ===" | tee -a "$RESULTS_DIR/scaling-log.txt"

    # HPA status
    echo "HPA:" | tee -a "$RESULTS_DIR/scaling-log.txt"
    kubectl get hpa -n "$NAMESPACE" --no-headers 2>/dev/null | tee -a "$RESULTS_DIR/scaling-log.txt" || echo "N/A"

    # Pod count
    POD_COUNT=$(kubectl get pods -n "$NAMESPACE" --no-headers 2>/dev/null | wc -l || echo "0")
    echo "Pods: $POD_COUNT" | tee -a "$RESULTS_DIR/scaling-log.txt"

    # GPU node count
    GPU_NODES=$(kubectl get nodes -l node.kubernetes.io/purpose=gpu --no-headers 2>/dev/null | wc -l || echo "0")
    echo "GPU Nodes: $GPU_NODES" | tee -a "$RESULTS_DIR/scaling-log.txt"

    echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"
done

# Wait for load test to complete
echo "Waiting for load test to complete..." | tee -a "$RESULTS_DIR/scaling-log.txt"
cd "$PROJECT_DIR/load-tests"
docker-compose logs --tail=50 >> "$RESULTS_DIR/locust-output.txt" 2>&1
docker-compose down

# Record final state
echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"
echo "=== Final State ===" | tee -a "$RESULTS_DIR/scaling-log.txt"
echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"

echo "HPA Status:" | tee -a "$RESULTS_DIR/scaling-log.txt"
kubectl get hpa -n "$NAMESPACE" 2>/dev/null | tee -a "$RESULTS_DIR/scaling-log.txt" || echo "No HPA found"
echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"

echo "Pods:" | tee -a "$RESULTS_DIR/scaling-log.txt"
kubectl get pods -n "$NAMESPACE" 2>/dev/null | tee -a "$RESULTS_DIR/scaling-log.txt" || echo "No pods found"
echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"

echo "Nodes:" | tee -a "$RESULTS_DIR/scaling-log.txt"
kubectl get nodes 2>/dev/null | tee -a "$RESULTS_DIR/scaling-log.txt" || echo "No nodes found"
echo "" | tee -a "$RESULTS_DIR/scaling-log.txt"

# Capture scaling events
echo "=== Scaling Events ===" | tee -a "$RESULTS_DIR/scaling-log.txt"
kubectl get events -n "$NAMESPACE" --sort-by='.lastTimestamp' 2>/dev/null | grep -E "(Scaled|Pulling|Created|Started|SuccessfulRescale)" | tee -a "$RESULTS_DIR/scaling-events.txt" || echo "No scaling events found"

# Copy load test results
cp "$PROJECT_DIR/load-tests/results/"*.csv "$RESULTS_DIR/" 2>/dev/null || true
cp "$PROJECT_DIR/load-tests/results/"*.html "$RESULTS_DIR/" 2>/dev/null || true

echo ""
echo "=============================================="
echo "Test Complete"
echo "=============================================="
echo "Results saved to: $RESULTS_DIR"
echo ""
echo "Files:"
ls -la "$RESULTS_DIR"
