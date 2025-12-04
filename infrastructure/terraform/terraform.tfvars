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
single_nat_gateway       = true # Cost saving: single NAT Gateway

# EKS
eks_cluster_version = "1.29"

# System Node Group
system_node_instance_types = ["t3.medium"]
system_node_min_size       = 1
system_node_max_size       = 2
system_node_desired_size   = 1

# GPU Node Group
gpu_node_instance_types = ["g5.xlarge"]
gpu_node_min_size       = 0     # Scale to zero when not in use
gpu_node_max_size       = 2
gpu_node_desired_size   = 0     # Start with zero GPU nodes
gpu_node_use_spot       = false  # Using On-Demand due to Spot capacity issues

# Domain Configuration
domain_name = "enjimenez.com"
subdomain   = "llm-api"

# Cost Optimization
enable_cluster_logging = false # Disable logging to save costs
log_retention_days     = 7

# Tags
tags = {
  Course    = "Diseno-Infraestructura-Escalable"
  Project   = "LLM-Autoscaling-EKS"
  Owner     = "student"
  Temporary = "true"
}
