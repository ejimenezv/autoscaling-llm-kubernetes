# Prompt 02: Terraform VPC and Networking Configuration

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. The previous prompt (01) created the project structure and foundational documentation.

**Previous Work Completed:**
- Project folder structure created
- `docs/01-case-definition.md` - KPIs and requirements defined
- `docs/02-model-selection.md` - Mistral 7B INT8 on g5.xlarge selected
- `docs/03-llm-patterns.md` - Continuous batching pattern selected
- `scripts/setup.sh` - Environment validation script

**Reference Documents:**
- Review `docs/02-model-selection.md` for infrastructure decisions
- Review `docs/01-case-definition.md` for requirements

## Objectives

1. Create Terraform provider and version configuration
2. Create Terraform variables for the project
3. Create VPC configuration with cost-optimized networking
4. Create Terraform outputs for VPC resources
5. Validate Terraform configuration

## Prerequisites

- Prompt 01 completed successfully
- AWS CLI configured with valid credentials
- Terraform installed (v1.5+)
- Run `./scripts/setup.sh` to verify environment

## Actions

### Step 1: Create Terraform Versions Configuration

Create `infrastructure/terraform/versions.tf`:

```hcl
# =============================================================================
# Terraform Version and Provider Requirements
# =============================================================================
# This file defines the required Terraform version and provider versions
# for the LLM Autoscaling EKS project.
# =============================================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.11"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}
```

**Validation:**
```bash
cd infrastructure/terraform
cat versions.tf
```

---

### Step 2: Create Terraform Variables

Create `infrastructure/terraform/variables.tf`:

```hcl
# =============================================================================
# Project Variables
# =============================================================================
# All configurable parameters for the LLM Autoscaling EKS infrastructure
# =============================================================================

# -----------------------------------------------------------------------------
# General Project Settings
# -----------------------------------------------------------------------------

variable "project_name" {
  description = "Name of the project, used for resource naming and tagging"
  type        = string
  default     = "llm-eks"
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "us-east-1"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]$", var.aws_region))
    error_message = "AWS region must be a valid region identifier."
  }
}

# -----------------------------------------------------------------------------
# Networking Configuration
# -----------------------------------------------------------------------------

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones_count" {
  description = "Number of availability zones to use (2 for cost savings, 3 for production)"
  type        = number
  default     = 2

  validation {
    condition     = var.availability_zones_count >= 2 && var.availability_zones_count <= 3
    error_message = "Availability zones count must be 2 or 3."
  }
}

variable "single_nat_gateway" {
  description = "Use a single NAT Gateway to save costs (true for dev, false for production)"
  type        = bool
  default     = true
}

# -----------------------------------------------------------------------------
# EKS Configuration
# -----------------------------------------------------------------------------

variable "eks_cluster_version" {
  description = "Kubernetes version for EKS cluster"
  type        = string
  default     = "1.29"
}

variable "eks_cluster_name" {
  description = "Name of the EKS cluster (auto-generated if not specified)"
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# Node Group Configuration
# -----------------------------------------------------------------------------

variable "system_node_instance_types" {
  description = "Instance types for system node group"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "system_node_min_size" {
  description = "Minimum number of system nodes"
  type        = number
  default     = 1
}

variable "system_node_max_size" {
  description = "Maximum number of system nodes"
  type        = number
  default     = 2
}

variable "system_node_desired_size" {
  description = "Desired number of system nodes"
  type        = number
  default     = 1
}

variable "gpu_node_instance_types" {
  description = "Instance types for GPU node group"
  type        = list(string)
  default     = ["g5.xlarge"]
}

variable "gpu_node_min_size" {
  description = "Minimum number of GPU nodes (0 for scale-to-zero)"
  type        = number
  default     = 0
}

variable "gpu_node_max_size" {
  description = "Maximum number of GPU nodes"
  type        = number
  default     = 2
}

variable "gpu_node_desired_size" {
  description = "Desired number of GPU nodes"
  type        = number
  default     = 0
}

variable "gpu_node_use_spot" {
  description = "Use spot instances for GPU nodes to save costs"
  type        = bool
  default     = true
}

# -----------------------------------------------------------------------------
# Domain and DNS Configuration
# -----------------------------------------------------------------------------

variable "domain_name" {
  description = "Root domain name (must have Route53 hosted zone)"
  type        = string
  default     = "enjimenez.com"
}

variable "subdomain" {
  description = "Subdomain for the LLM API"
  type        = string
  default     = "llm-api"
}

# -----------------------------------------------------------------------------
# Cost Optimization
# -----------------------------------------------------------------------------

variable "enable_cluster_logging" {
  description = "Enable EKS control plane logging (costs extra)"
  type        = bool
  default     = false
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 7
}

# -----------------------------------------------------------------------------
# Tags
# -----------------------------------------------------------------------------

variable "tags" {
  description = "Additional tags for all resources"
  type        = map(string)
  default     = {}
}

# -----------------------------------------------------------------------------
# Local Values (Computed)
# -----------------------------------------------------------------------------

locals {
  # Compute the EKS cluster name
  cluster_name = var.eks_cluster_name != "" ? var.eks_cluster_name : "${var.project_name}-${var.environment}"

  # Full domain name for the API
  api_domain = "${var.subdomain}.${var.domain_name}"

  # Common tags for all resources
  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
      Repository  = "autoscaling-llm-kubernetes"
    },
    var.tags
  )

  # Availability zones
  azs = slice(data.aws_availability_zones.available.names, 0, var.availability_zones_count)
}
```

**Validation:**
```bash
cat variables.tf
```

---

### Step 3: Create Main Terraform Configuration

Create `infrastructure/terraform/main.tf`:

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

### Step 4: Create VPC Configuration

Create `infrastructure/terraform/vpc.tf`:

```hcl
# =============================================================================
# VPC and Networking Configuration
# =============================================================================
# Creates a VPC with public and private subnets optimized for EKS
# Cost optimization: Single NAT Gateway (configurable)
# =============================================================================

# -----------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name                                        = "${local.cluster_name}-vpc"
    "kubernetes.io/cluster/${local.cluster_name}" = "shared"
  }
}

# -----------------------------------------------------------------------------
# Internet Gateway
# -----------------------------------------------------------------------------

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${local.cluster_name}-igw"
  }
}

# -----------------------------------------------------------------------------
# Public Subnets (for ALB/Ingress)
# -----------------------------------------------------------------------------

resource "aws_subnet" "public" {
  count = var.availability_zones_count

  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 4, count.index)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name                                        = "${local.cluster_name}-public-${local.azs[count.index]}"
    "kubernetes.io/cluster/${local.cluster_name}" = "shared"
    "kubernetes.io/role/elb"                    = "1"
  }
}

# -----------------------------------------------------------------------------
# Private Subnets (for EKS Nodes)
# -----------------------------------------------------------------------------

resource "aws_subnet" "private" {
  count = var.availability_zones_count

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, count.index + var.availability_zones_count)
  availability_zone = local.azs[count.index]

  tags = {
    Name                                        = "${local.cluster_name}-private-${local.azs[count.index]}"
    "kubernetes.io/cluster/${local.cluster_name}" = "shared"
    "kubernetes.io/role/internal-elb"           = "1"
  }
}

# -----------------------------------------------------------------------------
# Elastic IP for NAT Gateway
# -----------------------------------------------------------------------------

resource "aws_eip" "nat" {
  count  = var.single_nat_gateway ? 1 : var.availability_zones_count
  domain = "vpc"

  tags = {
    Name = var.single_nat_gateway ? "${local.cluster_name}-nat-eip" : "${local.cluster_name}-nat-eip-${local.azs[count.index]}"
  }

  depends_on = [aws_internet_gateway.main]
}

# -----------------------------------------------------------------------------
# NAT Gateway
# Cost Note: NAT Gateway costs ~$0.045/hour + data processing
# Using single NAT Gateway to save costs (not HA, but acceptable for dev)
# -----------------------------------------------------------------------------

resource "aws_nat_gateway" "main" {
  count = var.single_nat_gateway ? 1 : var.availability_zones_count

  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  tags = {
    Name = var.single_nat_gateway ? "${local.cluster_name}-nat" : "${local.cluster_name}-nat-${local.azs[count.index]}"
  }

  depends_on = [aws_internet_gateway.main]
}

# -----------------------------------------------------------------------------
# Route Tables - Public
# -----------------------------------------------------------------------------

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${local.cluster_name}-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  count = var.availability_zones_count

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# -----------------------------------------------------------------------------
# Route Tables - Private
# -----------------------------------------------------------------------------

resource "aws_route_table" "private" {
  count = var.single_nat_gateway ? 1 : var.availability_zones_count

  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main[var.single_nat_gateway ? 0 : count.index].id
  }

  tags = {
    Name = var.single_nat_gateway ? "${local.cluster_name}-private-rt" : "${local.cluster_name}-private-rt-${local.azs[count.index]}"
  }
}

resource "aws_route_table_association" "private" {
  count = var.availability_zones_count

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[var.single_nat_gateway ? 0 : count.index].id
}

# -----------------------------------------------------------------------------
# VPC Endpoints (Optional - reduces NAT Gateway data costs)
# Commented out to minimize initial costs, uncomment for production
# -----------------------------------------------------------------------------

# S3 Gateway Endpoint (free, reduces NAT costs)
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"

  route_table_ids = concat(
    [aws_route_table.public.id],
    aws_route_table.private[*].id
  )

  tags = {
    Name = "${local.cluster_name}-s3-endpoint"
  }
}

# ECR API Endpoint (commented - costs ~$0.01/hour per endpoint)
# resource "aws_vpc_endpoint" "ecr_api" {
#   vpc_id              = aws_vpc.main.id
#   service_name        = "com.amazonaws.${var.aws_region}.ecr.api"
#   vpc_endpoint_type   = "Interface"
#   subnet_ids          = aws_subnet.private[*].id
#   security_group_ids  = [aws_security_group.vpc_endpoints.id]
#   private_dns_enabled = true
#
#   tags = {
#     Name = "${local.cluster_name}-ecr-api-endpoint"
#   }
# }

# -----------------------------------------------------------------------------
# Security Group for VPC Endpoints (if using interface endpoints)
# -----------------------------------------------------------------------------

resource "aws_security_group" "vpc_endpoints" {
  name        = "${local.cluster_name}-vpc-endpoints-sg"
  description = "Security group for VPC endpoints"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.cluster_name}-vpc-endpoints-sg"
  }
}
```

**Validation:**
```bash
cat vpc.tf
```

---

### Step 5: Create Terraform Outputs

Create `infrastructure/terraform/outputs.tf`:

```hcl
# =============================================================================
# Terraform Outputs
# =============================================================================
# Outputs for use by other modules and for reference
# =============================================================================

# -----------------------------------------------------------------------------
# VPC Outputs
# -----------------------------------------------------------------------------

output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "vpc_cidr" {
  description = "CIDR block of the VPC"
  value       = aws_vpc.main.cidr_block
}

output "public_subnet_ids" {
  description = "IDs of the public subnets"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs of the private subnets"
  value       = aws_subnet.private[*].id
}

output "nat_gateway_ips" {
  description = "Elastic IPs of the NAT Gateways"
  value       = aws_eip.nat[*].public_ip
}

output "availability_zones" {
  description = "Availability zones used"
  value       = local.azs
}

# -----------------------------------------------------------------------------
# DNS Outputs
# -----------------------------------------------------------------------------

output "route53_zone_id" {
  description = "Route53 hosted zone ID"
  value       = data.aws_route53_zone.main.zone_id
}

output "api_domain" {
  description = "Full domain name for the API"
  value       = local.api_domain
}

# -----------------------------------------------------------------------------
# General Outputs
# -----------------------------------------------------------------------------

output "aws_region" {
  description = "AWS region"
  value       = var.aws_region
}

output "cluster_name" {
  description = "Name of the EKS cluster"
  value       = local.cluster_name
}

output "account_id" {
  description = "AWS Account ID"
  value       = data.aws_caller_identity.current.account_id
}
```

**Validation:**
```bash
cat outputs.tf
```

---

### Step 6: Update Architecture Documentation

Update `docs/04-architecture.md` with VPC architecture:

```markdown
# 04 - Architecture Documentation

## AWS Infrastructure Architecture

### VPC Architecture

```mermaid
flowchart TB
    subgraph AWS["AWS Cloud (us-east-1)"]
        subgraph VPC["VPC (10.0.0.0/16)"]
            subgraph PubSubnets["Public Subnets"]
                PS1["Public Subnet 1<br/>10.0.0.0/20<br/>us-east-1a"]
                PS2["Public Subnet 2<br/>10.0.16.0/20<br/>us-east-1b"]
            end

            subgraph PrivSubnets["Private Subnets"]
                PRS1["Private Subnet 1<br/>10.0.32.0/20<br/>us-east-1a"]
                PRS2["Private Subnet 2<br/>10.0.48.0/20<br/>us-east-1b"]
            end

            IGW["Internet Gateway"]
            NAT["NAT Gateway<br/>(Single for cost)"]

            IGW --> PS1
            IGW --> PS2
            PS1 --> NAT
            NAT --> PRS1
            NAT --> PRS2
        end

        R53["Route53<br/>llm-api.enjimenez.com"]
    end

    Internet((Internet)) --> R53
    R53 --> IGW
```

### Network Design Decisions

| Decision | Choice | Justification |
|----------|--------|---------------|
| Availability Zones | 2 AZs | Cost savings, sufficient for dev |
| NAT Gateway | Single | ~$32/month savings vs multi-AZ |
| VPC Endpoints | S3 only (Gateway) | Free, reduces NAT data costs |
| Subnet Size | /20 (4096 IPs) | Room for scaling |

### CIDR Allocation

| Subnet | CIDR | Available IPs | Purpose |
|--------|------|---------------|---------|
| Public 1 | 10.0.0.0/20 | 4091 | ALB, NAT Gateway |
| Public 2 | 10.0.16.0/20 | 4091 | ALB (multi-AZ) |
| Private 1 | 10.0.32.0/20 | 4091 | EKS Nodes |
| Private 2 | 10.0.48.0/20 | 4091 | EKS Nodes |

### Cost Considerations

**Monthly VPC Costs (Estimated):**
- NAT Gateway: ~$32 (1 gateway × $0.045/hr × 720 hrs)
- NAT Data Processing: ~$5-20 (depends on traffic)
- Elastic IP: $0 (attached to NAT)
- S3 Endpoint: $0 (Gateway endpoints are free)

**Total VPC Cost:** ~$37-52/month

---

## Component Architecture

*To be added in subsequent prompts:*
- EKS Cluster Architecture
- Node Group Architecture
- Application Architecture
- Observability Architecture
```

**Validation:**
- File exists at `docs/04-architecture.md`
- Contains VPC diagram

---

### Step 7: Validate Terraform Configuration

Execute the following validation steps:

```bash
# Navigate to terraform directory
cd infrastructure/terraform

# Initialize Terraform
terraform init

# Validate configuration
terraform validate

# Check formatting
terraform fmt -check

# Fix formatting if needed
terraform fmt

# Create a plan (without applying)
terraform plan -out=vpc.tfplan

# Review the plan
terraform show vpc.tfplan
```

**Expected Output:**
- `terraform init`: Successfully initialized
- `terraform validate`: Success! The configuration is valid.
- `terraform plan`: Shows resources to be created

**Important:** Do NOT apply the terraform yet. We will apply all infrastructure together in Prompt 05.

---

### Step 8: Update Deployment Log

Update `docs/deployment-log.md` with the completion of this prompt:

```markdown
## Prompt 02: Terraform VPC and Networking

**Date:** [CURRENT TIMESTAMP]
**Status:** Completed

### Files Created
- `infrastructure/terraform/versions.tf` - Provider requirements
- `infrastructure/terraform/variables.tf` - Project variables
- `infrastructure/terraform/main.tf` - Main configuration
- `infrastructure/terraform/vpc.tf` - VPC and networking
- `infrastructure/terraform/outputs.tf` - Output values
- `docs/04-architecture.md` - Architecture documentation (started)

### Terraform Validation
```
terraform init: [SUCCESS/FAILED]
terraform validate: [SUCCESS/FAILED]
terraform plan: [X resources to create]
```

### Resources Planned
- 1 VPC
- 1 Internet Gateway
- 2 Public Subnets
- 2 Private Subnets
- 1 NAT Gateway
- 1 Elastic IP
- Route Tables and Associations
- 1 S3 VPC Endpoint
- 1 Security Group for VPC Endpoints

### Notes
[Any issues or observations]
```

---

## Validation Checklist

After completing this prompt, verify:

- [ ] `infrastructure/terraform/versions.tf` exists with correct provider versions
- [ ] `infrastructure/terraform/variables.tf` exists with all required variables
- [ ] `infrastructure/terraform/main.tf` exists with provider configuration
- [ ] `infrastructure/terraform/vpc.tf` exists with VPC resources
- [ ] `infrastructure/terraform/outputs.tf` exists with output definitions
- [ ] `terraform init` completes successfully
- [ ] `terraform validate` returns success
- [ ] `terraform plan` shows expected resources
- [ ] `docs/04-architecture.md` contains VPC diagram

### Verification Commands

```bash
# Check all terraform files exist
ls -la infrastructure/terraform/*.tf

# Initialize and validate
cd infrastructure/terraform
terraform init
terraform validate

# Check plan
terraform plan -out=check.tfplan 2>&1 | head -50

# Count planned resources
terraform plan -out=check.tfplan 2>&1 | grep "Plan:"
```

---

## Deliverables

| File | Purpose | Status |
|------|---------|--------|
| `infrastructure/terraform/versions.tf` | Provider requirements | Created |
| `infrastructure/terraform/variables.tf` | Project variables | Created |
| `infrastructure/terraform/main.tf` | Main configuration | Created |
| `infrastructure/terraform/vpc.tf` | VPC and networking | Created |
| `infrastructure/terraform/outputs.tf` | Output values | Created |
| `docs/04-architecture.md` | Architecture diagrams | Updated |

---

## Next Steps

Proceed to **Prompt 03: Terraform EKS Cluster Configuration**

The next prompt will:
1. Create EKS cluster configuration
2. Define IAM roles for EKS
3. Configure node groups (system and GPU)
4. Set up EKS addons
