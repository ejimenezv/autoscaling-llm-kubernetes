#!/bin/bash
# AWS Cost Summary Script
# Shows costs for the LLM EKS project

set -e

echo "=============================================="
echo "AWS Cost Summary - LLM EKS Project"
echo "=============================================="
echo ""

# Get dates
END_DATE=$(date +%Y-%m-%d)
START_DATE=$(date -d "7 days ago" +%Y-%m-%d 2>/dev/null || date -v-7d +%Y-%m-%d 2>/dev/null || echo "2025-11-26")

echo "Period: $START_DATE to $END_DATE"
echo ""

# Get total costs
echo "=== Total Cost by Service ==="
aws ce get-cost-and-usage \
    --time-period Start=$START_DATE,End=$END_DATE \
    --granularity MONTHLY \
    --metrics "BlendedCost" \
    --group-by Type=DIMENSION,Key=SERVICE \
    --query 'ResultsByTime[].Groups[?to_number(Metrics.BlendedCost.Amount) > `0.01`].{Service: Keys[0], Cost: Metrics.BlendedCost.Amount}' \
    --output table 2>/dev/null || echo "Unable to fetch costs (Cost Explorer API may need to be enabled)"

echo ""
echo "=== Current Infrastructure ==="
echo ""
echo "Nodes:"
kubectl get nodes --no-headers 2>/dev/null | wc -l | xargs -I {} echo "  Total: {} nodes"
kubectl get nodes -l node.kubernetes.io/purpose=gpu --no-headers 2>/dev/null | wc -l | xargs -I {} echo "  GPU: {} nodes"

echo ""
echo "Pods (llm-serving):"
kubectl get pods -n llm-serving --no-headers 2>/dev/null | wc -l | xargs -I {} echo "  Total: {} pods"

echo ""
echo "=== Cost Estimates ==="
GPU_NODES=$(kubectl get nodes -l node.kubernetes.io/purpose=gpu --no-headers 2>/dev/null | wc -l)
echo "  GPU Nodes Running: $GPU_NODES"
echo "  Estimated GPU Cost: \$$(echo "$GPU_NODES * 0.20" | bc)/hour (Spot)"
echo "  Daily GPU Cost: \$$(echo "$GPU_NODES * 0.20 * 24" | bc)/day"
echo ""

echo "=== Cost Reduction Tips ==="
echo ""
echo "1. Scale GPU to zero when not testing:"
echo "   kubectl scale deployment vllm-server -n llm-serving --replicas=0"
echo ""
echo "2. Delete all resources when done:"
echo "   cd infrastructure && terraform destroy"
echo ""
echo "3. Check current spend in AWS Console:"
echo "   https://console.aws.amazon.com/cost-management/home"
echo ""
echo "=============================================="
