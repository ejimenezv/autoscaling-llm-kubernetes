# Prompt 03: Terraform EKS Cluster Configuration

## Context

You are continuing the implementation of an LLM Autoscaling API on AWS EKS. The previous prompts created the project structure and VPC configuration.

**Previous Work Completed:**
- Prompt 01: Project structure and documentation
- Prompt 02: VPC and networking Terraform configuration

**Files to Reference:**
- `infrastructure/terraform/variables.tf` - Contains node group variables
- `infrastructure/terraform/vpc.tf` - VPC resources we'll reference
- `docs/02-model-selection.md` - GPU instance selection (g5.xlarge)

## Objectives

1. Create EKS cluster Terraform configuration
2. Create IAM roles for EKS cluster and nodes
3. Configure node groups (system and GPU)
4. Set up EKS addons
5. Validate complete Terraform configuration

## Prerequisites

- Prompt 02 completed successfully
- `terraform init` and `terraform validate` pass
- VPC configuration is ready

## Actions

### Step 1: Create IAM Configuration

Create `infrastructure/terraform/iam.tf`:

```hcl
# =============================================================================
# IAM Roles and Policies for EKS
# =============================================================================
# Creates IAM roles for EKS cluster, node groups, and IRSA
# =============================================================================

# -----------------------------------------------------------------------------
# EKS Cluster IAM Role
# -----------------------------------------------------------------------------

resource "aws_iam_role" "eks_cluster" {
  name = "${local.cluster_name}-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "eks.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "${local.cluster_name}-cluster-role"
  }
}

resource "aws_iam_role_policy_attachment" "eks_cluster_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.eks_cluster.name
}

resource "aws_iam_role_policy_attachment" "eks_vpc_resource_controller" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSVPCResourceController"
  role       = aws_iam_role.eks_cluster.name
}

# -----------------------------------------------------------------------------
# EKS Node Group IAM Role
# -----------------------------------------------------------------------------

resource "aws_iam_role" "eks_nodes" {
  name = "${local.cluster_name}-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "${local.cluster_name}-node-role"
  }
}

resource "aws_iam_role_policy_attachment" "eks_worker_node_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
  role       = aws_iam_role.eks_nodes.name
}

resource "aws_iam_role_policy_attachment" "eks_cni_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  role       = aws_iam_role.eks_nodes.name
}

resource "aws_iam_role_policy_attachment" "eks_container_registry_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  role       = aws_iam_role.eks_nodes.name
}

resource "aws_iam_role_policy_attachment" "eks_ssm_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  role       = aws_iam_role.eks_nodes.name
}

# -----------------------------------------------------------------------------
# OIDC Provider for IRSA (IAM Roles for Service Accounts)
# -----------------------------------------------------------------------------

data "tls_certificate" "eks" {
  url = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

resource "aws_iam_openid_connect_provider" "eks" {
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.eks.certificates[0].sha1_fingerprint]
  url             = aws_eks_cluster.main.identity[0].oidc[0].issuer

  tags = {
    Name = "${local.cluster_name}-oidc-provider"
  }
}

# -----------------------------------------------------------------------------
# AWS Load Balancer Controller IAM Role (IRSA)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "aws_lb_controller" {
  name = "${local.cluster_name}-aws-lb-controller-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = aws_iam_openid_connect_provider.eks.arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:sub" = "system:serviceaccount:kube-system:aws-load-balancer-controller"
            "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })

  tags = {
    Name = "${local.cluster_name}-aws-lb-controller-role"
  }
}

resource "aws_iam_policy" "aws_lb_controller" {
  name        = "${local.cluster_name}-aws-lb-controller-policy"
  description = "IAM policy for AWS Load Balancer Controller"

  policy = file("${path.module}/policies/aws-lb-controller-policy.json")
}

resource "aws_iam_role_policy_attachment" "aws_lb_controller" {
  policy_arn = aws_iam_policy.aws_lb_controller.arn
  role       = aws_iam_role.aws_lb_controller.name
}

# -----------------------------------------------------------------------------
# External DNS IAM Role (IRSA)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "external_dns" {
  name = "${local.cluster_name}-external-dns-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = aws_iam_openid_connect_provider.eks.arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:sub" = "system:serviceaccount:kube-system:external-dns"
            "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })

  tags = {
    Name = "${local.cluster_name}-external-dns-role"
  }
}

resource "aws_iam_policy" "external_dns" {
  name        = "${local.cluster_name}-external-dns-policy"
  description = "IAM policy for External DNS"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "route53:ChangeResourceRecordSets"
        ]
        Resource = [
          "arn:aws:route53:::hostedzone/${data.aws_route53_zone.main.zone_id}"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "route53:ListHostedZones",
          "route53:ListResourceRecordSets"
        ]
        Resource = ["*"]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "external_dns" {
  policy_arn = aws_iam_policy.external_dns.arn
  role       = aws_iam_role.external_dns.name
}

# -----------------------------------------------------------------------------
# Cluster Autoscaler IAM Role (IRSA)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "cluster_autoscaler" {
  name = "${local.cluster_name}-cluster-autoscaler-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = aws_iam_openid_connect_provider.eks.arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:sub" = "system:serviceaccount:kube-system:cluster-autoscaler"
            "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })

  tags = {
    Name = "${local.cluster_name}-cluster-autoscaler-role"
  }
}

resource "aws_iam_policy" "cluster_autoscaler" {
  name        = "${local.cluster_name}-cluster-autoscaler-policy"
  description = "IAM policy for Cluster Autoscaler"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "autoscaling:DescribeAutoScalingGroups",
          "autoscaling:DescribeAutoScalingInstances",
          "autoscaling:DescribeLaunchConfigurations",
          "autoscaling:DescribeScalingActivities",
          "autoscaling:DescribeTags",
          "ec2:DescribeInstanceTypes",
          "ec2:DescribeLaunchTemplateVersions",
          "ec2:DescribeImages",
          "ec2:GetInstanceTypesFromInstanceRequirements",
          "eks:DescribeNodegroup"
        ]
        Resource = ["*"]
      },
      {
        Effect = "Allow"
        Action = [
          "autoscaling:SetDesiredCapacity",
          "autoscaling:TerminateInstanceInAutoScalingGroup"
        ]
        Resource = ["*"]
        Condition = {
          StringEquals = {
            "aws:ResourceTag/kubernetes.io/cluster/${local.cluster_name}" = "owned"
          }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "cluster_autoscaler" {
  policy_arn = aws_iam_policy.cluster_autoscaler.arn
  role       = aws_iam_role.cluster_autoscaler.name
}

# -----------------------------------------------------------------------------
# EBS CSI Driver IAM Role (IRSA)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "ebs_csi_driver" {
  name = "${local.cluster_name}-ebs-csi-driver-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = aws_iam_openid_connect_provider.eks.arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:sub" = "system:serviceaccount:kube-system:ebs-csi-controller-sa"
            "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })

  tags = {
    Name = "${local.cluster_name}-ebs-csi-driver-role"
  }
}

resource "aws_iam_role_policy_attachment" "ebs_csi_driver" {
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
  role       = aws_iam_role.ebs_csi_driver.name
}
```

**Validation:**
```bash
cat iam.tf
```

---

### Step 2: Create AWS Load Balancer Controller Policy File

Create `infrastructure/terraform/policies/aws-lb-controller-policy.json`:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "iam:CreateServiceLinkedRole"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "iam:AWSServiceName": "elasticloadbalancing.amazonaws.com"
        }
      }
    },
    {
      "Effect": "Allow",
      "Action": [
        "ec2:DescribeAccountAttributes",
        "ec2:DescribeAddresses",
        "ec2:DescribeAvailabilityZones",
        "ec2:DescribeInternetGateways",
        "ec2:DescribeVpcs",
        "ec2:DescribeVpcPeeringConnections",
        "ec2:DescribeSubnets",
        "ec2:DescribeSecurityGroups",
        "ec2:DescribeInstances",
        "ec2:DescribeNetworkInterfaces",
        "ec2:DescribeTags",
        "ec2:GetCoipPoolUsage",
        "ec2:DescribeCoipPools",
        "elasticloadbalancing:DescribeLoadBalancers",
        "elasticloadbalancing:DescribeLoadBalancerAttributes",
        "elasticloadbalancing:DescribeListeners",
        "elasticloadbalancing:DescribeListenerCertificates",
        "elasticloadbalancing:DescribeSSLPolicies",
        "elasticloadbalancing:DescribeRules",
        "elasticloadbalancing:DescribeTargetGroups",
        "elasticloadbalancing:DescribeTargetGroupAttributes",
        "elasticloadbalancing:DescribeTargetHealth",
        "elasticloadbalancing:DescribeTags"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "cognito-idp:DescribeUserPoolClient",
        "acm:ListCertificates",
        "acm:DescribeCertificate",
        "iam:ListServerCertificates",
        "iam:GetServerCertificate",
        "waf-regional:GetWebACL",
        "waf-regional:GetWebACLForResource",
        "waf-regional:AssociateWebACL",
        "waf-regional:DisassociateWebACL",
        "wafv2:GetWebACL",
        "wafv2:GetWebACLForResource",
        "wafv2:AssociateWebACL",
        "wafv2:DisassociateWebACL",
        "shield:GetSubscriptionState",
        "shield:DescribeProtection",
        "shield:CreateProtection",
        "shield:DeleteProtection"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "ec2:AuthorizeSecurityGroupIngress",
        "ec2:RevokeSecurityGroupIngress"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "ec2:CreateSecurityGroup"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "ec2:CreateTags"
      ],
      "Resource": "arn:aws:ec2:*:*:security-group/*",
      "Condition": {
        "StringEquals": {
          "ec2:CreateAction": "CreateSecurityGroup"
        },
        "Null": {
          "aws:RequestTag/elbv2.k8s.aws/cluster": "false"
        }
      }
    },
    {
      "Effect": "Allow",
      "Action": [
        "ec2:CreateTags",
        "ec2:DeleteTags"
      ],
      "Resource": "arn:aws:ec2:*:*:security-group/*",
      "Condition": {
        "Null": {
          "aws:RequestTag/elbv2.k8s.aws/cluster": "true",
          "aws:ResourceTag/elbv2.k8s.aws/cluster": "false"
        }
      }
    },
    {
      "Effect": "Allow",
      "Action": [
        "ec2:AuthorizeSecurityGroupIngress",
        "ec2:RevokeSecurityGroupIngress",
        "ec2:DeleteSecurityGroup"
      ],
      "Resource": "*",
      "Condition": {
        "Null": {
          "aws:ResourceTag/elbv2.k8s.aws/cluster": "false"
        }
      }
    },
    {
      "Effect": "Allow",
      "Action": [
        "elasticloadbalancing:CreateLoadBalancer",
        "elasticloadbalancing:CreateTargetGroup"
      ],
      "Resource": "*",
      "Condition": {
        "Null": {
          "aws:RequestTag/elbv2.k8s.aws/cluster": "false"
        }
      }
    },
    {
      "Effect": "Allow",
      "Action": [
        "elasticloadbalancing:CreateListener",
        "elasticloadbalancing:DeleteListener",
        "elasticloadbalancing:CreateRule",
        "elasticloadbalancing:DeleteRule"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "elasticloadbalancing:AddTags",
        "elasticloadbalancing:RemoveTags"
      ],
      "Resource": [
        "arn:aws:elasticloadbalancing:*:*:targetgroup/*/*",
        "arn:aws:elasticloadbalancing:*:*:loadbalancer/net/*/*",
        "arn:aws:elasticloadbalancing:*:*:loadbalancer/app/*/*"
      ],
      "Condition": {
        "Null": {
          "aws:RequestTag/elbv2.k8s.aws/cluster": "true",
          "aws:ResourceTag/elbv2.k8s.aws/cluster": "false"
        }
      }
    },
    {
      "Effect": "Allow",
      "Action": [
        "elasticloadbalancing:AddTags",
        "elasticloadbalancing:RemoveTags"
      ],
      "Resource": [
        "arn:aws:elasticloadbalancing:*:*:listener/net/*/*/*",
        "arn:aws:elasticloadbalancing:*:*:listener/app/*/*/*",
        "arn:aws:elasticloadbalancing:*:*:listener-rule/net/*/*/*",
        "arn:aws:elasticloadbalancing:*:*:listener-rule/app/*/*/*"
      ]
    },
    {
      "Effect": "Allow",
      "Action": [
        "elasticloadbalancing:ModifyLoadBalancerAttributes",
        "elasticloadbalancing:SetIpAddressType",
        "elasticloadbalancing:SetSecurityGroups",
        "elasticloadbalancing:SetSubnets",
        "elasticloadbalancing:DeleteLoadBalancer",
        "elasticloadbalancing:ModifyTargetGroup",
        "elasticloadbalancing:ModifyTargetGroupAttributes",
        "elasticloadbalancing:DeleteTargetGroup"
      ],
      "Resource": "*",
      "Condition": {
        "Null": {
          "aws:ResourceTag/elbv2.k8s.aws/cluster": "false"
        }
      }
    },
    {
      "Effect": "Allow",
      "Action": [
        "elasticloadbalancing:AddTags"
      ],
      "Resource": [
        "arn:aws:elasticloadbalancing:*:*:targetgroup/*/*",
        "arn:aws:elasticloadbalancing:*:*:loadbalancer/net/*/*",
        "arn:aws:elasticloadbalancing:*:*:loadbalancer/app/*/*"
      ],
      "Condition": {
        "StringEquals": {
          "elasticloadbalancing:CreateAction": [
            "CreateTargetGroup",
            "CreateLoadBalancer"
          ]
        },
        "Null": {
          "aws:RequestTag/elbv2.k8s.aws/cluster": "false"
        }
      }
    },
    {
      "Effect": "Allow",
      "Action": [
        "elasticloadbalancing:RegisterTargets",
        "elasticloadbalancing:DeregisterTargets"
      ],
      "Resource": "arn:aws:elasticloadbalancing:*:*:targetgroup/*/*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "elasticloadbalancing:SetWebAcl",
        "elasticloadbalancing:ModifyListener",
        "elasticloadbalancing:AddListenerCertificates",
        "elasticloadbalancing:RemoveListenerCertificates",
        "elasticloadbalancing:ModifyRule"
      ],
      "Resource": "*"
    }
  ]
}
```

**Execution:**
```bash
mkdir -p infrastructure/terraform/policies
# Create the policy file
```

---

### Step 3: Create EKS Cluster Configuration

Create `infrastructure/terraform/eks.tf`:

```hcl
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
    public_access_cidrs     = ["0.0.0.0/0"]  # Restrict in production
    security_group_ids      = [aws_security_group.eks_cluster.id]
  }

  # Logging configuration (minimal for cost savings)
  dynamic "enabled_cluster_log_types" {
    for_each = var.enable_cluster_logging ? [1] : []
    content {
      # Only enable essential logs to save costs
      # Uncomment as needed:
      # "api", "audit", "authenticator", "controllerManager", "scheduler"
    }
  }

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
```

**Validation:**
```bash
cat eks.tf
```

---

### Step 4: Create Node Groups Configuration

Create `infrastructure/terraform/node-groups.tf`:

```hcl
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
  capacity_type  = "ON_DEMAND"  # System nodes should be reliable

  scaling_config {
    desired_size = var.system_node_desired_size
    max_size     = var.system_node_max_size
    min_size     = var.system_node_min_size
  }

  update_config {
    max_unavailable = 1
  }

  labels = {
    role = "system"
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
    Name = "${local.cluster_name}-system-node-group"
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

  scaling_config {
    desired_size = var.gpu_node_desired_size
    max_size     = var.gpu_node_max_size
    min_size     = var.gpu_node_min_size
  }

  update_config {
    max_unavailable = 1
  }

  labels = {
    role = "gpu"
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
    Name = "${local.cluster_name}-gpu-node-group"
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
```

**Validation:**
```bash
cat node-groups.tf
```

---

### Step 5: Create EKS Addons Configuration

Create `infrastructure/terraform/addons.tf`:

```hcl
# =============================================================================
# EKS Addons Configuration
# =============================================================================
# Installs essential EKS addons
# =============================================================================

# -----------------------------------------------------------------------------
# VPC CNI Addon
# -----------------------------------------------------------------------------

resource "aws_eks_addon" "vpc_cni" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "vpc-cni"
  addon_version               = data.aws_eks_addon_version.vpc_cni.version
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  configuration_values = jsonencode({
    env = {
      ENABLE_PREFIX_DELEGATION = "true"
      WARM_PREFIX_TARGET       = "1"
    }
  })

  depends_on = [aws_eks_node_group.system]
}

data "aws_eks_addon_version" "vpc_cni" {
  addon_name         = "vpc-cni"
  kubernetes_version = aws_eks_cluster.main.version
  most_recent        = true
}

# -----------------------------------------------------------------------------
# CoreDNS Addon
# -----------------------------------------------------------------------------

resource "aws_eks_addon" "coredns" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "coredns"
  addon_version               = data.aws_eks_addon_version.coredns.version
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  depends_on = [aws_eks_node_group.system]
}

data "aws_eks_addon_version" "coredns" {
  addon_name         = "coredns"
  kubernetes_version = aws_eks_cluster.main.version
  most_recent        = true
}

# -----------------------------------------------------------------------------
# kube-proxy Addon
# -----------------------------------------------------------------------------

resource "aws_eks_addon" "kube_proxy" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "kube-proxy"
  addon_version               = data.aws_eks_addon_version.kube_proxy.version
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  depends_on = [aws_eks_node_group.system]
}

data "aws_eks_addon_version" "kube_proxy" {
  addon_name         = "kube-proxy"
  kubernetes_version = aws_eks_cluster.main.version
  most_recent        = true
}

# -----------------------------------------------------------------------------
# EBS CSI Driver Addon
# -----------------------------------------------------------------------------

resource "aws_eks_addon" "ebs_csi" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "aws-ebs-csi-driver"
  addon_version               = data.aws_eks_addon_version.ebs_csi.version
  service_account_role_arn    = aws_iam_role.ebs_csi_driver.arn
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  depends_on = [aws_eks_node_group.system]
}

data "aws_eks_addon_version" "ebs_csi" {
  addon_name         = "aws-ebs-csi-driver"
  kubernetes_version = aws_eks_cluster.main.version
  most_recent        = true
}
```

**Validation:**
```bash
cat addons.tf
```

---

### Step 6: Update Outputs

Update `infrastructure/terraform/outputs.tf` to add EKS outputs:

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
# EKS Outputs
# -----------------------------------------------------------------------------

output "eks_cluster_name" {
  description = "Name of the EKS cluster"
  value       = aws_eks_cluster.main.name
}

output "eks_cluster_endpoint" {
  description = "Endpoint for the EKS cluster API server"
  value       = aws_eks_cluster.main.endpoint
}

output "eks_cluster_certificate_authority" {
  description = "Certificate authority data for the EKS cluster"
  value       = aws_eks_cluster.main.certificate_authority[0].data
  sensitive   = true
}

output "eks_cluster_security_group_id" {
  description = "Security group ID for the EKS cluster"
  value       = aws_security_group.eks_cluster.id
}

output "eks_oidc_provider_arn" {
  description = "ARN of the OIDC provider for IRSA"
  value       = aws_iam_openid_connect_provider.eks.arn
}

output "eks_oidc_provider_url" {
  description = "URL of the OIDC provider"
  value       = aws_iam_openid_connect_provider.eks.url
}

# -----------------------------------------------------------------------------
# IAM Role Outputs (for Kubernetes service accounts)
# -----------------------------------------------------------------------------

output "aws_lb_controller_role_arn" {
  description = "IAM role ARN for AWS Load Balancer Controller"
  value       = aws_iam_role.aws_lb_controller.arn
}

output "external_dns_role_arn" {
  description = "IAM role ARN for External DNS"
  value       = aws_iam_role.external_dns.arn
}

output "cluster_autoscaler_role_arn" {
  description = "IAM role ARN for Cluster Autoscaler"
  value       = aws_iam_role.cluster_autoscaler.arn
}

output "ebs_csi_driver_role_arn" {
  description = "IAM role ARN for EBS CSI Driver"
  value       = aws_iam_role.ebs_csi_driver.arn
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

# -----------------------------------------------------------------------------
# Kubeconfig Command
# -----------------------------------------------------------------------------

output "kubeconfig_command" {
  description = "Command to update kubeconfig"
  value       = "aws eks update-kubeconfig --name ${aws_eks_cluster.main.name} --region ${var.aws_region}"
}
```

**Validation:**
```bash
cat outputs.tf
```

---

### Step 7: Update Architecture Documentation

Update `docs/04-architecture.md` with EKS architecture:

Add the following section to the existing file:

```markdown
## EKS Cluster Architecture

### Cluster Configuration

```mermaid
flowchart TB
    subgraph EKS["EKS Cluster"]
        subgraph CP["Control Plane (AWS Managed)"]
            API["API Server"]
            ETCD["etcd"]
            SCH["Scheduler"]
            CCM["Cloud Controller"]
        end

        subgraph NG["Node Groups"]
            subgraph SYS["System Node Group"]
                SN1["t3.medium<br/>System Workloads"]
            end
            subgraph GPU["GPU Node Group"]
                GN1["g5.xlarge<br/>A10G GPU<br/>LLM Inference"]
            end
        end
    end

    API --> SN1
    API --> GN1
```

### Node Group Specifications

| Node Group | Instance Type | Min | Max | Purpose | Capacity Type |
|------------|--------------|-----|-----|---------|---------------|
| System | t3.medium | 1 | 2 | System workloads, monitoring | On-Demand |
| GPU | g5.xlarge | 0 | 2 | LLM inference | Spot |

### GPU Node Configuration

- **Instance:** g5.xlarge
- **GPU:** NVIDIA A10G (24GB VRAM)
- **AMI:** Amazon Linux 2 GPU Optimized
- **Taint:** `nvidia.com/gpu=true:NoSchedule`
- **Labels:** `role=gpu`, `nvidia.com/gpu.present=true`

### IRSA (IAM Roles for Service Accounts)

| Service Account | IAM Role | Purpose |
|----------------|----------|---------|
| aws-load-balancer-controller | llm-eks-aws-lb-controller-role | Manage ALB/NLB |
| external-dns | llm-eks-external-dns-role | Manage Route53 records |
| cluster-autoscaler | llm-eks-cluster-autoscaler-role | Scale node groups |
| ebs-csi-controller-sa | llm-eks-ebs-csi-driver-role | Manage EBS volumes |

### Estimated Monthly Costs (EKS)

| Component | Cost/Hour | Hours/Month | Monthly Cost |
|-----------|-----------|-------------|--------------|
| EKS Control Plane | $0.10 | 720 | $72.00 |
| System Node (t3.medium) | $0.0416 | 720 | $29.95 |
| GPU Node (g5.xlarge Spot) | $0.50 | Variable | Variable |

**Minimum Monthly Cost (no GPU):** ~$102
**With GPU 8 hours/day:** ~$222
```

---

### Step 8: Validate Complete Terraform Configuration

Execute validation:

```bash
cd infrastructure/terraform

# Ensure policies directory exists
mkdir -p policies

# Initialize Terraform (re-run to pick up new providers)
terraform init

# Validate all configurations
terraform validate

# Format check
terraform fmt -check -recursive

# Fix formatting if needed
terraform fmt -recursive

# Create comprehensive plan
terraform plan -out=full.tfplan

# Show plan summary
terraform show -no-color full.tfplan | grep -E "^(#|Plan:)"
```

**Expected Output:**
- `terraform init`: Successfully initialized (may download additional providers)
- `terraform validate`: Success! The configuration is valid.
- `terraform plan`: Shows approximately 30-40 resources to be created

---

### Step 9: Update Deployment Log

Update `docs/deployment-log.md`:

```markdown
## Prompt 03: Terraform EKS Cluster Configuration

**Date:** [CURRENT TIMESTAMP]
**Status:** Completed

### Files Created
- `infrastructure/terraform/iam.tf` - IAM roles and policies
- `infrastructure/terraform/policies/aws-lb-controller-policy.json` - ALB controller policy
- `infrastructure/terraform/eks.tf` - EKS cluster configuration
- `infrastructure/terraform/node-groups.tf` - Node group configurations
- `infrastructure/terraform/addons.tf` - EKS addons

### Files Updated
- `infrastructure/terraform/outputs.tf` - Added EKS outputs
- `docs/04-architecture.md` - Added EKS architecture diagrams

### Terraform Validation
```
terraform init: [SUCCESS/FAILED]
terraform validate: [SUCCESS/FAILED]
terraform plan: [X resources to create]
```

### Resources Planned (EKS-specific)
- 1 EKS Cluster
- 2 Node Groups (system, gpu)
- 6 IAM Roles
- 4 EKS Addons
- OIDC Provider
- Security Groups

### Notes
[Any issues or observations]
```

---

## Validation Checklist

After completing this prompt, verify:

- [ ] `infrastructure/terraform/iam.tf` exists with all IAM roles
- [ ] `infrastructure/terraform/policies/aws-lb-controller-policy.json` exists
- [ ] `infrastructure/terraform/eks.tf` exists with cluster config
- [ ] `infrastructure/terraform/node-groups.tf` exists with both node groups
- [ ] `infrastructure/terraform/addons.tf` exists with all addons
- [ ] `infrastructure/terraform/outputs.tf` updated with EKS outputs
- [ ] `terraform init` completes successfully
- [ ] `terraform validate` returns success
- [ ] `terraform plan` shows expected resources (~30-40 total)
- [ ] `docs/04-architecture.md` contains EKS diagram

### Verification Commands

```bash
# List all terraform files
ls -la infrastructure/terraform/*.tf
ls -la infrastructure/terraform/policies/

# Validate
cd infrastructure/terraform
terraform init
terraform validate

# Check resource count in plan
terraform plan -out=check.tfplan 2>&1 | grep "Plan:"

# List planned resources
terraform show -no-color check.tfplan | grep "will be created"
```

---

## Deliverables

| File | Purpose | Status |
|------|---------|--------|
| `infrastructure/terraform/iam.tf` | IAM roles for EKS and IRSA | Created |
| `infrastructure/terraform/policies/aws-lb-controller-policy.json` | ALB controller IAM policy | Created |
| `infrastructure/terraform/eks.tf` | EKS cluster configuration | Created |
| `infrastructure/terraform/node-groups.tf` | Node group configurations | Created |
| `infrastructure/terraform/addons.tf` | EKS addons | Created |
| `infrastructure/terraform/outputs.tf` | Output definitions | Updated |
| `docs/04-architecture.md` | Architecture documentation | Updated |

---

## Next Steps

Proceed to **Prompt 04: Terraform Route53 and SSL Configuration**

The next prompt will:
1. Create ACM certificate for HTTPS
2. Configure Route53 DNS validation
3. Prepare ALB and External DNS helm configurations
