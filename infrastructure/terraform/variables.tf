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
