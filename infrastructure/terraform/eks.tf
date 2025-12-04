# =============================================================================
# EKS Cluster Configuration
# =============================================================================
# Creates the EKS control plane and security groups
# =============================================================================

# -----------------------------------------------------------------------------
# EKS Cluster Security Group
# -----------------------------------------------------------------------------

resource "aws_security_group" "eks_cluster" {
  name        = "${local.cluster_name}-cluster-sg"
  description = "Security group for EKS cluster control plane"
  vpc_id      = aws_vpc.main.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.cluster_name}-cluster-sg"
  }
}

# -----------------------------------------------------------------------------
# EKS Cluster
# -----------------------------------------------------------------------------

resource "aws_eks_cluster" "main" {
  name     = local.cluster_name
  role_arn = aws_iam_role.eks_cluster.arn
  version  = var.eks_cluster_version

  vpc_config {
    subnet_ids              = aws_subnet.private[*].id
    endpoint_private_access = true
    endpoint_public_access  = true
    public_access_cidrs     = ["0.0.0.0/0"] # Restrict in production
    security_group_ids      = [aws_security_group.eks_cluster.id]
  }

  # Logging configuration (minimal for cost savings)
  enabled_cluster_log_types = var.enable_cluster_logging ? ["api", "audit"] : []

  # Encryption configuration (optional - uses AWS managed key)
  # Uncomment for production:
  # encryption_config {
  #   provider {
  #     key_arn = aws_kms_key.eks.arn
  #   }
  #   resources = ["secrets"]
  # }

  depends_on = [
    aws_iam_role_policy_attachment.eks_cluster_policy,
    aws_iam_role_policy_attachment.eks_vpc_resource_controller
  ]

  tags = {
    Name = local.cluster_name
  }
}

# -----------------------------------------------------------------------------
# CloudWatch Log Group for EKS (if logging enabled)
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "eks" {
  count = var.enable_cluster_logging ? 1 : 0

  name              = "/aws/eks/${local.cluster_name}/cluster"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${local.cluster_name}-logs"
  }
}
