# Deployed AWS Resources

## Deployment Summary

**Deployment Date:** 2025-11-29
**Deployment Time:** ~12 minutes
**Total Resources Created:** 59
**Terraform State:** `infrastructure/terraform/terraform.tfstate`

---

## Quick Access Commands

```bash
# Configure kubectl
aws eks update-kubeconfig --name llm-eks-dev --region us-east-1

# ECR Login
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin 846760064287.dkr.ecr.us-east-1.amazonaws.com

# Validate cluster
./scripts/validate-cluster.sh
```

---

## AWS Account Information

| Property | Value |
|----------|-------|
| Account ID | `846760064287` |
| Region | `us-east-1` |
| Availability Zones | `us-east-1a`, `us-east-1b` |

---

## EKS Cluster

| Property | Value |
|----------|-------|
| Cluster Name | `llm-eks-dev` |
| Kubernetes Version | `1.29` |
| Endpoint | `https://BFE6A16A7E081A4A2ACAC8771771E017.gr7.us-east-1.eks.amazonaws.com` |
| Security Group | `sg-0fe1b0f9cb7ad0343` |
| OIDC Provider | `oidc.eks.us-east-1.amazonaws.com/id/BFE6A16A7E081A4A2ACAC8771771E017` |

### Node Groups

| Node Group | Instance Type | Min | Max | Desired | Spot |
|------------|---------------|-----|-----|---------|------|
| System | `t3.medium` | 1 | 2 | 1 | No |
| GPU | `g5.xlarge` | 0 | 2 | 0 | Yes |

---

## VPC Networking

| Resource | ID/CIDR |
|----------|---------|
| VPC | `vpc-0fe1b6c2d2b1c2930` |
| VPC CIDR | `10.0.0.0/16` |
| Internet Gateway | `igw-09def51e663839ec1` |
| NAT Gateway | `nat-0e28745232b8eadeb` |
| NAT Gateway IP | `44.205.148.238` |
| S3 VPC Endpoint | `vpce-0daffe0b4f14999c7` |

### Subnets

| Type | Subnet ID | AZ |
|------|-----------|-----|
| Public | `subnet-071cf8caf83c789a0` | us-east-1a |
| Public | `subnet-03e3c175d7e87b317` | us-east-1b |
| Private | `subnet-0746af2906584adb9` | us-east-1a |
| Private | `subnet-0bdd963f68c9dd01e` | us-east-1b |

---

## ECR Repositories

| Repository | URL |
|------------|-----|
| LLM Server | `846760064287.dkr.ecr.us-east-1.amazonaws.com/llm-eks-dev/llm-server` |
| API Gateway | `846760064287.dkr.ecr.us-east-1.amazonaws.com/llm-eks-dev/api-gateway` |

---

## ACM Certificates

| Domain | ARN | Status |
|--------|-----|--------|
| `llm-api.enjimenez.com` | `arn:aws:acm:us-east-1:846760064287:certificate/bd14933a-c23d-4c8a-b2e6-0f725cdfb829` | ISSUED |
| `grafana.enjimenez.com` | `arn:aws:acm:us-east-1:846760064287:certificate/2a89e7f2-9806-4252-b2d0-7d916c8f26ed` | ISSUED |

---

## IAM Roles (IRSA)

| Service | Role Name | ARN |
|---------|-----------|-----|
| AWS Load Balancer Controller | `llm-eks-dev-aws-lb-controller-role` | `arn:aws:iam::846760064287:role/llm-eks-dev-aws-lb-controller-role` |
| External DNS | `llm-eks-dev-external-dns-role` | `arn:aws:iam::846760064287:role/llm-eks-dev-external-dns-role` |
| Cluster Autoscaler | `llm-eks-dev-cluster-autoscaler-role` | `arn:aws:iam::846760064287:role/llm-eks-dev-cluster-autoscaler-role` |
| EBS CSI Driver | `llm-eks-dev-ebs-csi-driver-role` | `arn:aws:iam::846760064287:role/llm-eks-dev-ebs-csi-driver-role` |
| EKS Cluster | `llm-eks-dev-cluster-role` | N/A |
| EKS Nodes | `llm-eks-dev-node-role` | N/A |

---

## IAM Policies

| Policy Name | ARN |
|-------------|-----|
| AWS LB Controller | `arn:aws:iam::846760064287:policy/llm-eks-dev-aws-lb-controller-policy` |
| External DNS | `arn:aws:iam::846760064287:policy/llm-eks-dev-external-dns-policy` |
| Cluster Autoscaler | `arn:aws:iam::846760064287:policy/llm-eks-dev-cluster-autoscaler-policy` |

---

## Kubernetes Components (Helm/EKS Addons)

### EKS Addons

| Addon | Status |
|-------|--------|
| vpc-cni | Installed |
| kube-proxy | Installed |
| coredns | Installed |
| aws-ebs-csi-driver | Installed |

### Helm Releases

| Release | Namespace | Status |
|---------|-----------|--------|
| aws-load-balancer-controller | kube-system | Deployed |
| external-dns | kube-system | Deployed |
| cluster-autoscaler | kube-system | Deployed |
| metrics-server | kube-system | Deployed |

---

## DNS Configuration

| Property | Value |
|----------|-------|
| Route53 Zone | `enjimenez.com` |
| Zone ID | `Z13QRDZ12XNTJM` |
| API Subdomain | `llm-api.enjimenez.com` |
| Grafana Subdomain | `grafana.enjimenez.com` |

---

## Cost Optimization Features

- **Single NAT Gateway:** Cost saving by using one NAT Gateway for both AZs
- **GPU Spot Instances:** GPU nodes use Spot instances for up to 70% savings
- **Scale to Zero:** GPU node group starts with 0 instances
- **No Cluster Logging:** CloudWatch logging disabled to reduce costs

---

## Estimated Costs

| Component | Hourly | Daily |
|-----------|--------|-------|
| EKS Control Plane | $0.10 | $2.40 |
| NAT Gateway | $0.045 + data | ~$1.08 |
| System Node (t3.medium) | $0.0416 | ~$1.00 |
| **Base Infrastructure** | **~$0.19** | **~$4.50** |
| GPU Node (g5.xlarge Spot) | $0.30-0.40/each | ~$7-10/each |

---

## Cleanup Instructions

To destroy all resources:

```bash
cd infrastructure/terraform
terraform destroy
```

⚠️ **Warning:** This will delete all resources including data in ECR and any Kubernetes workloads.

---

## Next Steps

1. Build and push Docker images to ECR
2. Deploy Kubernetes manifests for LLM server and API gateway
3. Configure HPA (Horizontal Pod Autoscaler)
4. Set up monitoring with Prometheus/Grafana
5. Test auto-scaling functionality
