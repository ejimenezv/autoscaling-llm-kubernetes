# Prompt 04: Terraform Route53 and SSL Configuration

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. The previous prompts created the project structure, VPC, and EKS cluster configuration.

**Previous Work Completed:**
- Prompt 01: Project structure and documentation
- Prompt 02: VPC and networking Terraform configuration
- Prompt 03: EKS cluster, IAM, and node groups configuration

**Files to Reference:**
- `infrastructure/terraform/variables.tf` - Contains domain variables
- `infrastructure/terraform/main.tf` - Contains Route53 data source
- `infrastructure/terraform/outputs.tf` - Current outputs

## Objectives

1. Create ACM certificate for HTTPS (llm-api.enjimenez.com)
2. Configure DNS validation for the certificate
3. Create ECR repositories for container images
4. Prepare Helm values for AWS Load Balancer Controller
5. Complete Terraform validation

## Prerequisites

- Prompt 03 completed successfully
- Route53 hosted zone for enjimenez.com exists in AWS account
- `terraform validate` passes for existing configuration

## Actions

### Step 1: Create ACM Certificate Configuration

Create `infrastructure/terraform/acm.tf`:

```hcl
# =============================================================================
# ACM Certificate Configuration
# =============================================================================
# Creates SSL/TLS certificate for the LLM API endpoint
# Uses DNS validation via Route53
# =============================================================================

# -----------------------------------------------------------------------------
# ACM Certificate
# -----------------------------------------------------------------------------

resource "aws_acm_certificate" "api" {
  domain_name       = local.api_domain
  validation_method = "DNS"

  # Optional: Add wildcard for future subdomains
  # subject_alternative_names = ["*.${var.domain_name}"]

  lifecycle {
    create_before_destroy = true
  }

  tags = {
    Name = "${local.cluster_name}-api-certificate"
  }
}

# -----------------------------------------------------------------------------
# DNS Validation Records
# -----------------------------------------------------------------------------

resource "aws_route53_record" "acm_validation" {
  for_each = {
    for dvo in aws_acm_certificate.api.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  }

  allow_overwrite = true
  name            = each.value.name
  records         = [each.value.record]
  ttl             = 60
  type            = each.value.type
  zone_id         = data.aws_route53_zone.main.zone_id
}

# -----------------------------------------------------------------------------
# Certificate Validation
# -----------------------------------------------------------------------------

resource "aws_acm_certificate_validation" "api" {
  certificate_arn         = aws_acm_certificate.api.arn
  validation_record_fqdns = [for record in aws_route53_record.acm_validation : record.fqdn]

  timeouts {
    create = "10m"
  }
}

# -----------------------------------------------------------------------------
# Optional: Grafana Certificate (for monitoring access)
# -----------------------------------------------------------------------------

resource "aws_acm_certificate" "grafana" {
  domain_name       = "grafana.${var.domain_name}"
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = {
    Name = "${local.cluster_name}-grafana-certificate"
  }
}

resource "aws_route53_record" "grafana_acm_validation" {
  for_each = {
    for dvo in aws_acm_certificate.grafana.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  }

  allow_overwrite = true
  name            = each.value.name
  records         = [each.value.record]
  ttl             = 60
  type            = each.value.type
  zone_id         = data.aws_route53_zone.main.zone_id
}

resource "aws_acm_certificate_validation" "grafana" {
  certificate_arn         = aws_acm_certificate.grafana.arn
  validation_record_fqdns = [for record in aws_route53_record.grafana_acm_validation : record.fqdn]

  timeouts {
    create = "10m"
  }
}
```

**Validation:**
```bash
cat acm.tf
```

---

### Step 2: Create ECR Repository Configuration

Create `infrastructure/terraform/ecr.tf`:

```hcl
# =============================================================================
# ECR Repository Configuration
# =============================================================================
# Creates container registries for the LLM server and API gateway images
# =============================================================================

# -----------------------------------------------------------------------------
# ECR Repository for LLM Server
# -----------------------------------------------------------------------------

resource "aws_ecr_repository" "llm_server" {
  name                 = "${local.cluster_name}/llm-server"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name = "${local.cluster_name}-llm-server"
  }
}

# Lifecycle policy - keep last 5 images
resource "aws_ecr_lifecycle_policy" "llm_server" {
  repository = aws_ecr_repository.llm_server.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep last 5 images"
        selection = {
          tagStatus     = "any"
          countType     = "imageCountMoreThan"
          countNumber   = 5
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}

# -----------------------------------------------------------------------------
# ECR Repository for API Gateway
# -----------------------------------------------------------------------------

resource "aws_ecr_repository" "api_gateway" {
  name                 = "${local.cluster_name}/api-gateway"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name = "${local.cluster_name}-api-gateway"
  }
}

# Lifecycle policy - keep last 5 images
resource "aws_ecr_lifecycle_policy" "api_gateway" {
  repository = aws_ecr_repository.api_gateway.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep last 5 images"
        selection = {
          tagStatus     = "any"
          countType     = "imageCountMoreThan"
          countNumber   = 5
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}
```

**Validation:**
```bash
cat ecr.tf
```

---

### Step 3: Create Kubernetes and Helm Provider Configuration

Update `infrastructure/terraform/main.tf` to add Kubernetes and Helm providers:

```hcl
# =============================================================================
# Main Terraform Configuration
# =============================================================================
# Provider configuration and data sources for the LLM EKS project
# =============================================================================

# -----------------------------------------------------------------------------
# AWS Provider Configuration
# -----------------------------------------------------------------------------

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}

# -----------------------------------------------------------------------------
# Kubernetes Provider Configuration
# Note: This provider is configured after the EKS cluster is created
# -----------------------------------------------------------------------------

provider "kubernetes" {
  host                   = aws_eks_cluster.main.endpoint
  cluster_ca_certificate = base64decode(aws_eks_cluster.main.certificate_authority[0].data)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", aws_eks_cluster.main.name, "--region", var.aws_region]
  }
}

# -----------------------------------------------------------------------------
# Helm Provider Configuration
# -----------------------------------------------------------------------------

provider "helm" {
  kubernetes {
    host                   = aws_eks_cluster.main.endpoint
    cluster_ca_certificate = base64decode(aws_eks_cluster.main.certificate_authority[0].data)

    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", aws_eks_cluster.main.name, "--region", var.aws_region]
    }
  }
}

# -----------------------------------------------------------------------------
# Data Sources
# -----------------------------------------------------------------------------

# Get available AZs in the region
data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

# Get current AWS account ID
data "aws_caller_identity" "current" {}

# Get current AWS region
data "aws_region" "current" {}

# Get the Route53 hosted zone for domain
data "aws_route53_zone" "main" {
  name         = var.domain_name
  private_zone = false
}

# -----------------------------------------------------------------------------
# Random suffix for unique naming
# -----------------------------------------------------------------------------

resource "random_string" "suffix" {
  length  = 4
  special = false
  upper   = false
}
```

**Validation:**
```bash
cat main.tf
```

---

### Step 4: Create Helm Releases for Cluster Components

Create `infrastructure/terraform/helm-releases.tf`:

```hcl
# =============================================================================
# Helm Releases for Cluster Components
# =============================================================================
# Installs AWS Load Balancer Controller, External DNS, and Cluster Autoscaler
# =============================================================================

# -----------------------------------------------------------------------------
# AWS Load Balancer Controller
# -----------------------------------------------------------------------------

resource "helm_release" "aws_load_balancer_controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "1.6.2"
  namespace  = "kube-system"

  set {
    name  = "clusterName"
    value = aws_eks_cluster.main.name
  }

  set {
    name  = "serviceAccount.create"
    value = "true"
  }

  set {
    name  = "serviceAccount.name"
    value = "aws-load-balancer-controller"
  }

  set {
    name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = aws_iam_role.aws_lb_controller.arn
  }

  set {
    name  = "region"
    value = var.aws_region
  }

  set {
    name  = "vpcId"
    value = aws_vpc.main.id
  }

  depends_on = [
    aws_eks_node_group.system,
    aws_iam_role_policy_attachment.aws_lb_controller
  ]
}

# -----------------------------------------------------------------------------
# External DNS
# -----------------------------------------------------------------------------

resource "helm_release" "external_dns" {
  name       = "external-dns"
  repository = "https://kubernetes-sigs.github.io/external-dns"
  chart      = "external-dns"
  version    = "1.14.3"
  namespace  = "kube-system"

  set {
    name  = "provider"
    value = "aws"
  }

  set {
    name  = "aws.region"
    value = var.aws_region
  }

  set {
    name  = "domainFilters[0]"
    value = var.domain_name
  }

  set {
    name  = "policy"
    value = "sync"
  }

  set {
    name  = "serviceAccount.create"
    value = "true"
  }

  set {
    name  = "serviceAccount.name"
    value = "external-dns"
  }

  set {
    name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = aws_iam_role.external_dns.arn
  }

  set {
    name  = "txtOwnerId"
    value = local.cluster_name
  }

  depends_on = [
    aws_eks_node_group.system,
    aws_iam_role_policy_attachment.external_dns
  ]
}

# -----------------------------------------------------------------------------
# Cluster Autoscaler
# -----------------------------------------------------------------------------

resource "helm_release" "cluster_autoscaler" {
  name       = "cluster-autoscaler"
  repository = "https://kubernetes.github.io/autoscaler"
  chart      = "cluster-autoscaler"
  version    = "9.35.0"
  namespace  = "kube-system"

  set {
    name  = "autoDiscovery.clusterName"
    value = aws_eks_cluster.main.name
  }

  set {
    name  = "awsRegion"
    value = var.aws_region
  }

  set {
    name  = "rbac.serviceAccount.create"
    value = "true"
  }

  set {
    name  = "rbac.serviceAccount.name"
    value = "cluster-autoscaler"
  }

  set {
    name  = "rbac.serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = aws_iam_role.cluster_autoscaler.arn
  }

  # Scale down settings for cost optimization
  set {
    name  = "extraArgs.scale-down-delay-after-add"
    value = "5m"
  }

  set {
    name  = "extraArgs.scale-down-unneeded-time"
    value = "5m"
  }

  set {
    name  = "extraArgs.scale-down-utilization-threshold"
    value = "0.5"
  }

  # Enable scale to zero for GPU nodes
  set {
    name  = "extraArgs.skip-nodes-with-system-pods"
    value = "false"
  }

  depends_on = [
    aws_eks_node_group.system,
    aws_iam_role_policy_attachment.cluster_autoscaler
  ]
}

# -----------------------------------------------------------------------------
# Metrics Server (for HPA)
# -----------------------------------------------------------------------------

resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server"
  chart      = "metrics-server"
  version    = "3.11.0"
  namespace  = "kube-system"

  set {
    name  = "args[0]"
    value = "--kubelet-preferred-address-types=InternalIP"
  }

  depends_on = [aws_eks_node_group.system]
}
```

**Validation:**
```bash
cat helm-releases.tf
```

---

### Step 5: Update Outputs with ACM and ECR Information

Update `infrastructure/terraform/outputs.tf` to add new outputs:

Add the following to the existing outputs file:

```hcl
# -----------------------------------------------------------------------------
# ACM Certificate Outputs
# -----------------------------------------------------------------------------

output "acm_certificate_arn" {
  description = "ARN of the ACM certificate for the API"
  value       = aws_acm_certificate.api.arn
}

output "acm_certificate_domain" {
  description = "Domain name of the ACM certificate"
  value       = aws_acm_certificate.api.domain_name
}

output "acm_certificate_status" {
  description = "Status of the ACM certificate"
  value       = aws_acm_certificate.api.status
}

output "grafana_certificate_arn" {
  description = "ARN of the ACM certificate for Grafana"
  value       = aws_acm_certificate.grafana.arn
}

# -----------------------------------------------------------------------------
# ECR Repository Outputs
# -----------------------------------------------------------------------------

output "ecr_llm_server_repository_url" {
  description = "URL of the ECR repository for LLM server"
  value       = aws_ecr_repository.llm_server.repository_url
}

output "ecr_api_gateway_repository_url" {
  description = "URL of the ECR repository for API gateway"
  value       = aws_ecr_repository.api_gateway.repository_url
}

output "ecr_registry_id" {
  description = "ECR registry ID"
  value       = aws_ecr_repository.llm_server.registry_id
}

# -----------------------------------------------------------------------------
# Docker Login Command
# -----------------------------------------------------------------------------

output "ecr_login_command" {
  description = "Command to login to ECR"
  value       = "aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin ${aws_ecr_repository.llm_server.registry_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
}
```

**Validation:**
```bash
cat outputs.tf
```

---

### Step 6: Create a tfvars File for the Project

Create `infrastructure/terraform/terraform.tfvars`:

```hcl
# =============================================================================
# Terraform Variables Values
# =============================================================================
# Project-specific values for the LLM Autoscaling EKS infrastructure
# =============================================================================

# General Settings
project_name = "llm-eks"
environment  = "dev"
aws_region   = "us-east-1"

# Networking
vpc_cidr                 = "10.0.0.0/16"
availability_zones_count = 2
single_nat_gateway       = true  # Cost saving: single NAT Gateway

# EKS
eks_cluster_version = "1.29"

# System Node Group
system_node_instance_types = ["t3.medium"]
system_node_min_size       = 1
system_node_max_size       = 2
system_node_desired_size   = 1

# GPU Node Group
gpu_node_instance_types = ["g5.xlarge"]
gpu_node_min_size       = 0   # Scale to zero when not in use
gpu_node_max_size       = 2
gpu_node_desired_size   = 0   # Start with zero GPU nodes
gpu_node_use_spot       = true  # Cost saving: use Spot instances

# Domain Configuration
domain_name = "enjimenez.com"
subdomain   = "llm-api"

# Cost Optimization
enable_cluster_logging = false  # Disable logging to save costs
log_retention_days     = 7

# Tags
tags = {
  Course    = "Diseno-Infraestructura-Escalable"
  Project   = "LLM-Autoscaling-EKS"
  Owner     = "student"
  Temporary = "true"
}
```

**Validation:**
```bash
cat terraform.tfvars
```

---

### Step 7: Validate Complete Terraform Configuration

Execute validation:

```bash
cd infrastructure/terraform

# Re-initialize to ensure all providers are downloaded
terraform init -upgrade

# Validate configuration
terraform validate

# Format all files
terraform fmt -recursive

# Create comprehensive plan
terraform plan -out=complete.tfplan

# Show plan summary
terraform show -no-color complete.tfplan | grep -E "^(#|Plan:)" | head -20

# Count resources
terraform show -no-color complete.tfplan | grep "will be created" | wc -l
```

**Expected Output:**
- `terraform init`: Successfully initialized
- `terraform validate`: Success! The configuration is valid.
- `terraform plan`: Shows approximately 40-50 resources to be created

---

### Step 8: Update Architecture Documentation

Update `docs/04-architecture.md` with complete architecture:

Add the following section:

```markdown
## DNS and SSL Architecture

### Certificate Flow

```mermaid
sequenceDiagram
    participant TF as Terraform
    participant ACM as AWS ACM
    participant R53 as Route53
    participant DNS as DNS System

    TF->>ACM: Request Certificate
    ACM->>TF: Return CNAME validation
    TF->>R53: Create validation record
    R53->>DNS: Propagate record
    DNS->>ACM: Validate ownership
    ACM->>TF: Certificate Issued
```

### Domain Configuration

| Domain | Purpose | Certificate |
|--------|---------|-------------|
| llm-api.enjimenez.com | LLM API endpoint | ACM validated |
| grafana.enjimenez.com | Monitoring dashboard | ACM validated |

### Container Registry

| Repository | Purpose | Lifecycle |
|------------|---------|-----------|
| llm-eks/llm-server | vLLM container | Keep last 5 |
| llm-eks/api-gateway | FastAPI gateway | Keep last 5 |

## Complete Architecture Diagram

```mermaid
flowchart TB
    subgraph Internet
        User((User))
    end

    subgraph AWS["AWS Cloud (us-east-1)"]
        R53["Route53<br/>llm-api.enjimenez.com"]
        ACM["ACM Certificate"]

        subgraph VPC["VPC (10.0.0.0/16)"]
            subgraph Public["Public Subnets"]
                ALB["Application<br/>Load Balancer"]
                NAT["NAT Gateway"]
            end

            subgraph Private["Private Subnets"]
                subgraph EKS["EKS Cluster"]
                    subgraph System["System Nodes"]
                        ALBC["ALB Controller"]
                        ExtDNS["External DNS"]
                        CA["Cluster Autoscaler"]
                        Prom["Prometheus"]
                        Graf["Grafana"]
                    end

                    subgraph GPU["GPU Nodes (Spot)"]
                        VLLM["vLLM Server<br/>Mistral 7B"]
                    end

                    GW["API Gateway"]
                end
            end
        end

        ECR["ECR<br/>Container Registry"]
    end

    User --> R53
    R53 --> ALB
    ALB --> GW
    GW --> VLLM
    ACM -.-> ALB
    ECR -.-> VLLM
    ECR -.-> GW
    ExtDNS --> R53
    ALBC --> ALB
    CA --> GPU
```

## Resource Summary

### Total Terraform Resources

| Category | Count | Key Resources |
|----------|-------|---------------|
| Networking | ~15 | VPC, Subnets, NAT, IGW, Routes |
| EKS | ~20 | Cluster, Node Groups, Addons, OIDC |
| IAM | ~15 | Roles, Policies, Attachments |
| DNS/SSL | ~6 | ACM Certs, Route53 Records |
| ECR | ~4 | Repositories, Lifecycle Policies |
| Helm | ~4 | ALB Controller, External DNS, etc. |
| **Total** | **~64** | |
```

---

### Step 9: Update Deployment Log

Update `docs/deployment-log.md`:

```markdown
## Prompt 04: Terraform Route53 and SSL Configuration

**Date:** [CURRENT TIMESTAMP]
**Status:** Completed

### Files Created
- `infrastructure/terraform/acm.tf` - ACM certificate configuration
- `infrastructure/terraform/ecr.tf` - ECR repository configuration
- `infrastructure/terraform/helm-releases.tf` - Helm releases for cluster components
- `infrastructure/terraform/terraform.tfvars` - Variable values

### Files Updated
- `infrastructure/terraform/main.tf` - Added Kubernetes and Helm providers
- `infrastructure/terraform/outputs.tf` - Added ACM and ECR outputs
- `docs/04-architecture.md` - Complete architecture documentation

### Terraform Validation
```
terraform init: [SUCCESS/FAILED]
terraform validate: [SUCCESS/FAILED]
terraform plan: [X resources to create]
```

### Resources Planned (DNS/SSL/ECR specific)
- 2 ACM Certificates
- 4 Route53 Records (validation)
- 2 ECR Repositories
- 4 Helm Releases

### Notes
[Any issues or observations]
```

---

## Validation Checklist

After completing this prompt, verify:

- [ ] `infrastructure/terraform/acm.tf` exists with certificate config
- [ ] `infrastructure/terraform/ecr.tf` exists with repository config
- [ ] `infrastructure/terraform/helm-releases.tf` exists with all releases
- [ ] `infrastructure/terraform/terraform.tfvars` exists with values
- [ ] `infrastructure/terraform/main.tf` updated with K8s/Helm providers
- [ ] `infrastructure/terraform/outputs.tf` updated with new outputs
- [ ] `terraform init -upgrade` completes successfully
- [ ] `terraform validate` returns success
- [ ] `terraform plan` shows ~40-50 resources

### Verification Commands

```bash
# List all terraform files
ls -la infrastructure/terraform/*.tf

# Check tfvars exists
cat infrastructure/terraform/terraform.tfvars

# Full validation
cd infrastructure/terraform
terraform init -upgrade
terraform validate
terraform plan -out=final.tfplan 2>&1 | tail -20
```

---

## Deliverables

| File | Purpose | Status |
|------|---------|--------|
| `infrastructure/terraform/acm.tf` | ACM certificate configuration | Created |
| `infrastructure/terraform/ecr.tf` | ECR repositories | Created |
| `infrastructure/terraform/helm-releases.tf` | Cluster components | Created |
| `infrastructure/terraform/terraform.tfvars` | Variable values | Created |
| `infrastructure/terraform/main.tf` | Providers (updated) | Updated |
| `infrastructure/terraform/outputs.tf` | Outputs (updated) | Updated |
| `docs/04-architecture.md` | Complete architecture | Updated |

---

## Important Notes

### Before Proceeding to Prompt 05

1. **Route53 Hosted Zone:** Ensure the hosted zone for `enjimenez.com` exists in your AWS account
2. **Domain Ownership:** The domain must be configured to use AWS nameservers
3. **Cost Warning:** Applying Terraform will start incurring costs immediately

### Estimated Costs After Deployment

| Resource | Hourly Cost | Daily Cost (24h) |
|----------|-------------|------------------|
| EKS Control Plane | $0.10 | $2.40 |
| NAT Gateway | $0.045 | $1.08 |
| System Node (t3.medium) | $0.0416 | $1.00 |
| ALB | $0.0225 | $0.54 |
| **Minimum (no GPU)** | **$0.21** | **$5.02** |
| GPU Node (Spot) | $0.50 | Variable |

---

## Next Steps

Proceed to **Prompt 05: Deploy AWS Infrastructure**

The next prompt will:
1. Apply Terraform configuration
2. Deploy all AWS resources
3. Configure kubectl access
4. Validate the EKS cluster
