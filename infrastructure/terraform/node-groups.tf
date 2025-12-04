# =============================================================================
# EKS Node Groups Configuration
# =============================================================================
# Creates managed node groups for system workloads and GPU workloads
# =============================================================================

# -----------------------------------------------------------------------------
# System Node Group (for non-GPU workloads)
# -----------------------------------------------------------------------------

resource "aws_eks_node_group" "system" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${local.cluster_name}-system"
  node_role_arn   = aws_iam_role.eks_nodes.arn
  subnet_ids      = aws_subnet.private[*].id

  instance_types = var.system_node_instance_types
  capacity_type  = "ON_DEMAND" # System nodes should be reliable

  scaling_config {
    desired_size = var.system_node_desired_size
    max_size     = var.system_node_max_size
    min_size     = var.system_node_min_size
  }

  update_config {
    max_unavailable = 1
  }

  labels = {
    role                         = "system"
    "node.kubernetes.io/purpose" = "system"
  }

  # Taint to prevent regular workloads on system nodes (optional)
  # taint {
  #   key    = "CriticalAddonsOnly"
  #   value  = "true"
  #   effect = "PREFER_NO_SCHEDULE"
  # }

  depends_on = [
    aws_iam_role_policy_attachment.eks_worker_node_policy,
    aws_iam_role_policy_attachment.eks_cni_policy,
    aws_iam_role_policy_attachment.eks_container_registry_policy,
  ]

  tags = {
    Name                                              = "${local.cluster_name}-system-node-group"
    "k8s.io/cluster-autoscaler/${local.cluster_name}" = "owned"
    "k8s.io/cluster-autoscaler/enabled"               = "true"
  }

  lifecycle {
    ignore_changes = [scaling_config[0].desired_size]
  }
}

# -----------------------------------------------------------------------------
# GPU Node Group (for LLM inference)
# -----------------------------------------------------------------------------

resource "aws_eks_node_group" "gpu" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${local.cluster_name}-gpu"
  node_role_arn   = aws_iam_role.eks_nodes.arn
  subnet_ids      = aws_subnet.private[*].id

  instance_types = var.gpu_node_instance_types
  capacity_type  = var.gpu_node_use_spot ? "SPOT" : "ON_DEMAND"

  # Use GPU-optimized AMI
  ami_type = "AL2_x86_64_GPU"

  # Larger disk for model downloads and container images
  disk_size = 100

  scaling_config {
    desired_size = var.gpu_node_desired_size
    max_size     = var.gpu_node_max_size
    min_size     = var.gpu_node_min_size
  }

  update_config {
    max_unavailable = 1
  }

  labels = {
    role                         = "gpu"
    "node.kubernetes.io/purpose" = "gpu"
    "nvidia.com/gpu.present"     = "true"
  }

  # Taint GPU nodes so only GPU workloads schedule on them
  taint {
    key    = "nvidia.com/gpu"
    value  = "true"
    effect = "NO_SCHEDULE"
  }

  depends_on = [
    aws_iam_role_policy_attachment.eks_worker_node_policy,
    aws_iam_role_policy_attachment.eks_cni_policy,
    aws_iam_role_policy_attachment.eks_container_registry_policy,
  ]

  tags = {
    Name                                              = "${local.cluster_name}-gpu-node-group"
    "k8s.io/cluster-autoscaler/${local.cluster_name}" = "owned"
    "k8s.io/cluster-autoscaler/enabled"               = "true"
    "kubernetes.io/cluster/${local.cluster_name}"     = "owned"
  }

  lifecycle {
    ignore_changes = [scaling_config[0].desired_size]
  }
}

# -----------------------------------------------------------------------------
# Launch Template for GPU Nodes (Optional - for custom configuration)
# Uncomment if you need custom user data or disk configuration
# -----------------------------------------------------------------------------

# resource "aws_launch_template" "gpu" {
#   name = "${local.cluster_name}-gpu-launch-template"
#
#   block_device_mappings {
#     device_name = "/dev/xvda"
#     ebs {
#       volume_size           = 100  # Larger root volume for model caching
#       volume_type           = "gp3"
#       delete_on_termination = true
#       encrypted             = true
#     }
#   }
#
#   # Custom user data for GPU setup
#   user_data = base64encode(<<-EOF
#     #!/bin/bash
#     # Pre-pull large container images
#     # Configure NVIDIA settings
#     EOF
#   )
#
#   tag_specifications {
#     resource_type = "instance"
#     tags = {
#       Name = "${local.cluster_name}-gpu-node"
#     }
#   }
# }
