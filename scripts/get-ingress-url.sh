#!/bin/bash
# =============================================================================
# Get Ingress URL Script
# =============================================================================

echo "Checking Ingress status..."
echo ""

# Get Ingress details
kubectl get ingress -n llm-serving

echo ""
echo "ALB Hostname:"
ALB_HOSTNAME=$(kubectl get ingress llm-api-ingress -n llm-serving -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null)

if [ -n "$ALB_HOSTNAME" ]; then
    echo "  $ALB_HOSTNAME"
    echo ""
    echo "API Endpoints:"
    echo "  HTTP:  http://$ALB_HOSTNAME/"
    echo "  HTTPS: https://llm-api.enjimenez.com/"
    echo ""
    echo "Test commands:"
    echo "  curl https://llm-api.enjimenez.com/health"
    echo "  curl https://llm-api.enjimenez.com/v1/models"
else
    echo "  ALB not yet provisioned. Check ingress events:"
    kubectl describe ingress llm-api-ingress -n llm-serving | tail -20
fi
