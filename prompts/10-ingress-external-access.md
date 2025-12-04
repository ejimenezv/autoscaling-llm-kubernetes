# Prompt 10: Create Ingress and Expose API

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. Kubernetes manifests for the application are created.

**Previous Work Completed:**
- Prompts 01-08: Infrastructure and images
- Prompt 09: Kubernetes manifests created

**Files to Reference:**
- Terraform outputs for ACM certificate ARN
- `kubernetes/gateway/service.yaml` - Gateway service

## Objectives

1. Create Ingress resource for external access
2. Configure ALB annotations for AWS Load Balancer Controller
3. Set up HTTPS with ACM certificate
4. Configure health checks
5. Validate Ingress configuration

## Prerequisites

- Prompt 09 completed
- ACM certificate issued (from Terraform)
- AWS Load Balancer Controller running

## Actions

### Step 1: Get ACM Certificate ARN

```bash
cd infrastructure/terraform
ACM_CERT_ARN=$(terraform output -raw acm_certificate_arn)
echo "Certificate ARN: $ACM_CERT_ARN"
cd ../..
```

### Step 2: Create Ingress Resource

Create `kubernetes/ingress/ingress.yaml`:

```yaml
# =============================================================================
# Ingress Configuration
# =============================================================================
# AWS ALB Ingress for external access to the LLM API
# =============================================================================

apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: llm-api-ingress
  namespace: llm-serving
  labels:
    app: llm-api
  annotations:
    # ALB Ingress Controller annotations
    kubernetes.io/ingress.class: alb
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip

    # SSL/TLS Configuration
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTP": 80}, {"HTTPS": 443}]'
    alb.ingress.kubernetes.io/ssl-redirect: "443"
    # UPDATE THIS with your actual ACM certificate ARN
    alb.ingress.kubernetes.io/certificate-arn: "${ACM_CERTIFICATE_ARN}"
    alb.ingress.kubernetes.io/ssl-policy: ELBSecurityPolicy-TLS13-1-2-2021-06

    # Health Check Configuration
    alb.ingress.kubernetes.io/healthcheck-path: /health
    alb.ingress.kubernetes.io/healthcheck-port: "8080"
    alb.ingress.kubernetes.io/healthcheck-interval-seconds: "15"
    alb.ingress.kubernetes.io/healthcheck-timeout-seconds: "5"
    alb.ingress.kubernetes.io/healthy-threshold-count: "2"
    alb.ingress.kubernetes.io/unhealthy-threshold-count: "3"

    # Target Group Configuration
    alb.ingress.kubernetes.io/target-group-attributes: >-
      deregistration_delay.timeout_seconds=30,
      stickiness.enabled=false

    # Load Balancer Attributes
    alb.ingress.kubernetes.io/load-balancer-attributes: >-
      idle_timeout.timeout_seconds=120,
      routing.http.drop_invalid_header_fields.enabled=true

    # Tags for the ALB
    alb.ingress.kubernetes.io/tags: >-
      Project=llm-eks,
      Environment=dev,
      ManagedBy=kubernetes

    # External DNS annotation
    external-dns.alpha.kubernetes.io/hostname: llm-api.enjimenez.com

spec:
  ingressClassName: alb
  rules:
    - host: llm-api.enjimenez.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: api-gateway
                port:
                  number: 80
```

### Step 3: Create IngressClass (if not exists)

Create `kubernetes/ingress/ingressclass.yaml`:

```yaml
# =============================================================================
# Ingress Class for ALB
# =============================================================================

apiVersion: networking.k8s.io/v1
kind: IngressClass
metadata:
  name: alb
  annotations:
    ingressclass.kubernetes.io/is-default-class: "false"
spec:
  controller: ingress.k8s.aws/alb
```

### Step 4: Update Ingress with Actual Certificate ARN

Update the ingress with actual values:

```bash
# Get ACM certificate ARN from terraform
ACM_CERT_ARN=$(cd infrastructure/terraform && terraform output -raw acm_certificate_arn)

# Replace placeholder in ingress.yaml
sed -i "s|\${ACM_CERTIFICATE_ARN}|$ACM_CERT_ARN|g" kubernetes/ingress/ingress.yaml

# Verify the replacement
grep "certificate-arn" kubernetes/ingress/ingress.yaml
```

### Step 5: Validate Ingress Configuration

```bash
# Dry-run apply
kubectl apply --dry-run=client -f kubernetes/ingress/

# Check if ALB controller is running
kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller

# Check IngressClass
kubectl get ingressclass
```

### Step 6: Create Network Policy (Optional Security)

Create `kubernetes/ingress/network-policy.yaml`:

```yaml
# =============================================================================
# Network Policy for LLM Serving
# =============================================================================
# Restricts traffic flow within the llm-serving namespace
# =============================================================================

apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: llm-serving-policy
  namespace: llm-serving
spec:
  podSelector: {}
  policyTypes:
    - Ingress
    - Egress

  ingress:
    # Allow traffic from ALB (any source for simplicity)
    - from: []
      ports:
        - protocol: TCP
          port: 8080

    # Allow internal namespace communication
    - from:
        - namespaceSelector:
            matchLabels:
              name: llm-serving
      ports:
        - protocol: TCP
          port: 8000
        - protocol: TCP
          port: 8080

    # Allow Prometheus scraping from monitoring namespace
    - from:
        - namespaceSelector:
            matchLabels:
              name: monitoring
      ports:
        - protocol: TCP
          port: 8000
        - protocol: TCP
          port: 8080

  egress:
    # Allow all egress (for HuggingFace downloads, etc.)
    - to: []
```

### Step 7: Create Script to Get Ingress URL

Create `scripts/get-ingress-url.sh`:

```bash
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
```

Make executable:
```bash
chmod +x scripts/get-ingress-url.sh
```

### Step 8: Update Deployment Log

```markdown
## Prompt 10: Create Ingress and Expose API

**Date:** [CURRENT TIMESTAMP]
**Status:** Completed

### Ingress Configuration
- Host: llm-api.enjimenez.com
- ALB: Internet-facing
- SSL: ACM certificate attached
- Health Check: /health on port 8080

### Files Created
- `kubernetes/ingress/ingress.yaml` - ALB Ingress
- `kubernetes/ingress/ingressclass.yaml` - IngressClass
- `kubernetes/ingress/network-policy.yaml` - Network security
- `scripts/get-ingress-url.sh` - URL retrieval script

### Validation
- [ ] Ingress manifest validates
- [ ] Certificate ARN updated
- [ ] Network policy created
```

---

## Validation Checklist

- [ ] `kubernetes/ingress/ingress.yaml` exists with correct certificate ARN
- [ ] `kubernetes/ingress/ingressclass.yaml` exists
- [ ] `kubernetes/ingress/network-policy.yaml` exists
- [ ] All manifests pass dry-run validation
- [ ] `scripts/get-ingress-url.sh` created

---

## Next Steps

Proceed to **Prompt 11: Create Helm Chart for Complete Deployment**
