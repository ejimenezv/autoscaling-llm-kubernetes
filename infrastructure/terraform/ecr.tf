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
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 5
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
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 5
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}
