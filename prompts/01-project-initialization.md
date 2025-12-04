# Prompt 01: Project Initialization and Documentation Foundation

## Context

You are starting the implementation of an LLM Autoscaling API on AWS EKS. The complete project requirements are defined in `Proyecto2_LLM_Autoscalable_Kubernetes.md` at the repository root.

This is the first prompt in a series of 24 prompts that will guide you through the complete implementation. Each prompt builds upon the previous work.

**Project Goal:** Deploy an autoscaling LLM API using open-source models on AWS EKS with GPU support, complete CI/CD, observability, and comprehensive documentation - all while minimizing costs.

**Key Decisions Already Made:**
- Cloud Provider: AWS EKS
- Infrastructure as Code: Terraform
- Domain: enjimenez.com (subdomains available)
- Focus: Minimum cost while meeting all requirements

## Objectives

1. Create the complete project folder structure
2. Create foundational documentation for Case Definition (Component 1)
3. Create Model Selection documentation (Component 2)
4. Create LLM Design Patterns documentation (Component 3)
5. Create a setup validation script
6. Initialize the deployment log

## Prerequisites

- Git repository initialized
- Access to the project requirements file `Proyecto2_LLM_Autoscalable_Kubernetes.md`
- AWS CLI installed (will be configured in this prompt)

## Actions

### Step 0: Configure AWS CLI

Before proceeding, you need to configure the AWS CLI with your credentials.

**Option A: Using Access Keys (Recommended for this project)**

1. Log into the AWS Console
2. Go to IAM → Users → Your User → Security Credentials
3. Create Access Key (select "Command Line Interface (CLI)")
4. Save the Access Key ID and Secret Access Key

```bash
# Configure AWS CLI
aws configure
```

When prompted, enter:
- **AWS Access Key ID:** [Your Access Key ID]
- **AWS Secret Access Key:** [Your Secret Access Key]
- **Default region name:** us-east-1
- **Default output format:** json

**Option B: Using AWS SSO (if your organization uses it)**

```bash
aws configure sso
# Follow the prompts to authenticate via browser
```

**Validate AWS Configuration:**

```bash
# Verify credentials are working
aws sts get-caller-identity

# Expected output:
# {
#     "UserId": "AIDAXXXXXXXXXXXXXXXXX",
#     "Account": "123456789012",
#     "Arn": "arn:aws:iam::123456789012:user/your-username"
# }
```

**Required IAM Permissions:**

Your AWS user/role needs the following permissions (or AdministratorAccess for simplicity):
- EKS full access
- EC2 full access
- VPC full access
- IAM limited access (create roles/policies)
- ECR full access
- Route53 full access
- ACM full access
- CloudWatch Logs
- Auto Scaling

**If the above command fails:**
- Check that your access keys are correct
- Verify your IAM user has sufficient permissions
- Check if MFA is required for your account

---

### Step 1: Create Project Folder Structure

Create the following directory structure:

```
autoscaling-llm-kubernetes/
├── docs/
│   └── runbooks/
├── infrastructure/
│   └── terraform/
├── docker/
│   ├── llm-server/
│   └── api-gateway/
│       └── app/
├── kubernetes/
│   ├── base/
│   ├── llm/
│   ├── gateway/
│   ├── ingress/
│   ├── monitoring/
│   │   └── grafana-dashboards/
│   └── gpu-operator/
├── helm/
│   └── llm-api/
│       └── templates/
├── ci-cd/
│   └── .github/
│       └── workflows/
├── load-tests/
│   ├── locust/
│   └── results/
├── scripts/
├── examples/
│   ├── python/
│   └── javascript/
└── prompts/
```

**Execution:**
```bash
# Create all directories
mkdir -p docs/runbooks
mkdir -p infrastructure/terraform
mkdir -p docker/llm-server
mkdir -p docker/api-gateway/app
mkdir -p kubernetes/base
mkdir -p kubernetes/llm
mkdir -p kubernetes/gateway
mkdir -p kubernetes/ingress
mkdir -p kubernetes/monitoring/grafana-dashboards
mkdir -p kubernetes/gpu-operator
mkdir -p helm/llm-api/templates
mkdir -p ci-cd/.github/workflows
mkdir -p load-tests/locust
mkdir -p load-tests/results
mkdir -p scripts
mkdir -p examples/python
mkdir -p examples/javascript
```

**Validation:**
```bash
# Verify structure was created
find . -type d -name ".*" -prune -o -type d -print | head -40
```

---

### Step 2: Create Case Definition Document (Component 1)

Create `docs/01-case-definition.md` with comprehensive case definition:

```markdown
# 01 - Case Definition: Autoscaling LLM API on AWS EKS

## Project Overview

### Objective
Implement a production-ready, autoscaling Large Language Model (LLM) API on AWS Elastic Kubernetes Service (EKS) that can handle variable load while optimizing for cost efficiency.

### Scope
- Deploy an open-source LLM using vLLM serving engine
- Implement horizontal and vertical pod autoscaling
- Configure GPU node autoscaling
- Establish comprehensive observability
- Create CI/CD pipeline for automated deployments
- Document all components for academic and production use

### Target Users
- Developers integrating LLM capabilities into applications
- Data scientists requiring API access to language models
- System administrators managing the infrastructure

---

## Key Performance Indicators (KPIs)

### 1. Tokens per Second (Tokens/s)
- **Definition:** Number of tokens generated per second per pod
- **Target:** >= 30 tokens/s for Mistral 7B INT8
- **Measurement:** vLLM metrics endpoint + Prometheus
- **Importance:** Directly impacts user experience and throughput capacity

### 2. Latency Distribution
| Percentile | Target | Critical Threshold |
|------------|--------|-------------------|
| P50 | < 200ms | < 400ms |
| P90 | < 500ms | < 800ms |
| P99 | < 800ms | < 1500ms |

- **Definition:** Time from request receipt to first token (TTFT) and total completion time
- **Measurement:** API Gateway metrics + Prometheus histograms

### 3. GPU Utilization
- **Target:** 60-80% during normal operation
- **Alert Threshold:** > 90% sustained for 5 minutes
- **Measurement:** NVIDIA DCGM Exporter metrics
- **Importance:** Indicates efficient resource usage and scaling needs

### 4. Throughput (Requests/s)
- **Target:** >= 10 req/s per GPU pod (depends on prompt length)
- **Measurement:** API Gateway request counter
- **Scaling Trigger:** > 8 req/s sustained triggers HPA

### 5. Cost per Hour (GPU Nodes)
| Configuration | Estimated Cost/Hour |
|--------------|---------------------|
| g5.xlarge On-Demand | $1.006 |
| g5.xlarge Spot | $0.40-0.60 |
| Scale-to-zero (idle) | $0.00 GPU cost |

- **Target:** Minimize cost while meeting latency SLAs
- **Strategy:** Spot instances + aggressive scale-down

---

## Success Criteria

### Functional Requirements
- [ ] API accepts OpenAI-compatible chat completion requests
- [ ] API returns streaming and non-streaming responses
- [ ] Health endpoints respond correctly
- [ ] Authentication mechanism in place (API keys)

### Performance Requirements
- [ ] P99 latency < 1500ms for 100-token completions
- [ ] Handles 50 concurrent users without degradation
- [ ] Autoscaling responds within 2 minutes of load increase
- [ ] GPU nodes scale to zero after 10 minutes of inactivity

### Operational Requirements
- [ ] Grafana dashboards show all KPIs
- [ ] Alerts fire for threshold breaches
- [ ] CI/CD pipeline deploys without manual intervention
- [ ] Documentation enables independent operation

### Cost Requirements
- [ ] GPU costs < $0.60/hour using spot instances
- [ ] Total infrastructure < $200/month at minimum usage
- [ ] Clear cost attribution per component

---

## System Constraints

### Technical Constraints
- AWS EKS as the Kubernetes platform
- GPU instance type: g5.xlarge (NVIDIA A10G, 24GB VRAM)
- Model size: Must fit in 24GB VRAM with quantization
- Region: us-east-1 (cost-effective, good availability)

### Business Constraints
- Minimize cloud spend (academic project)
- Must be fully destroyable via Terraform
- Use domain: llm-api.enjimenez.com

### Compliance Constraints
- No PII stored in logs
- API access logged for audit
- Secrets managed via Kubernetes Secrets (or AWS Secrets Manager)

---

## Risk Assessment

| Risk | Probability | Impact | Mitigation |
|------|-------------|--------|------------|
| GPU spot instance interruption | Medium | High | Pod disruption budget, checkpointing |
| Model download timeout | Low | Medium | Pre-pull images, init containers |
| Cost overrun | Medium | High | Scale-to-zero, alerts on spend |
| Latency SLA breach | Medium | Medium | Proper HPA thresholds, monitoring |
| Security vulnerability | Low | High | Image scanning, network policies |

---

## Architecture Preview

```
┌─────────────────────────────────────────────────────────────────┐
│                         AWS Cloud                                │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                        VPC                                 │  │
│  │  ┌─────────────┐    ┌─────────────────────────────────┐   │  │
│  │  │   Public    │    │         Private Subnets          │   │  │
│  │  │   Subnets   │    │  ┌─────────────────────────────┐ │   │  │
│  │  │             │    │  │       EKS Cluster           │ │   │  │
│  │  │  ┌───────┐  │    │  │  ┌───────┐    ┌──────────┐  │ │   │  │
│  │  │  │  ALB  │──┼────┼──┼─▶│Gateway│───▶│vLLM Pod  │  │ │   │  │
│  │  │  └───────┘  │    │  │  └───────┘    │(GPU Node)│  │ │   │  │
│  │  │             │    │  │               └──────────┘  │ │   │  │
│  │  └─────────────┘    │  └─────────────────────────────┘ │   │  │
│  │                      └─────────────────────────────────┘   │  │
│  └───────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
```

---

## Timeline Considerations

This is an academic project with the following phases:
1. Infrastructure Setup (Terraform)
2. Application Deployment (Kubernetes/Helm)
3. Testing and Validation (Load tests)
4. Documentation (Final report)
5. Cleanup (Resource destruction)

All resources will be destroyed after project completion to eliminate costs.

---

## References

- Project Requirements: `Proyecto2_LLM_Autoscalable_Kubernetes.md`
- vLLM Documentation: https://docs.vllm.ai/
- AWS EKS Best Practices: https://aws.github.io/aws-eks-best-practices/
- NVIDIA GPU Operator: https://docs.nvidia.com/datacenter/cloud-native/gpu-operator/
```

**Validation:**
- File exists at `docs/01-case-definition.md`
- Contains all 5 KPIs with targets
- Contains success criteria checklist

---

### Step 3: Create Model Selection Document (Component 2)

Create `docs/02-model-selection.md`:

```markdown
# 02 - Model Selection and Infrastructure Requirements

## Model Comparison Analysis

### Available Open-Source Models

| Model | Parameters | Base VRAM | INT8 VRAM | Throughput* | License |
|-------|------------|-----------|-----------|-------------|---------|
| Llama 3 8B | 8B | ~16GB | ~8GB | 35 tok/s | Llama 3 |
| Llama 3 70B | 70B | ~140GB | ~70GB | 15 tok/s | Llama 3 |
| Mistral 7B | 7B | ~14GB | ~7GB | 40 tok/s | Apache 2.0 |
| Mistral 8x22B MoE | 141B | ~280GB | ~140GB | 20 tok/s | Apache 2.0 |
| Gemma 2B | 2B | ~4GB | ~2GB | 60 tok/s | Gemma |
| Gemma 7B | 7B | ~14GB | ~7GB | 38 tok/s | Gemma |
| Qwen 2.5 7B | 7B | ~14GB | ~7GB | 42 tok/s | Apache 2.0 |

*Throughput estimates on A10G GPU with vLLM, batch size 1

---

## Selected Model: Mistral 7B Instruct v0.2

### Justification

1. **VRAM Efficiency**
   - Full precision (FP16): ~14GB
   - INT8 Quantization: ~7GB
   - Fits comfortably in A10G (24GB) with room for KV cache

2. **Performance**
   - Strong instruction-following capability
   - Competitive with larger models on benchmarks
   - Fast inference due to moderate size

3. **Licensing**
   - Apache 2.0 license
   - No commercial restrictions
   - Open weights, no gating

4. **Community Support**
   - Excellent vLLM integration
   - Well-documented
   - Active community

### Alternative: Gemma 2B (Cost-Optimized)
If cost is the primary concern, Gemma 2B offers:
- Significantly lower VRAM (~2GB INT8)
- Higher throughput (~60 tok/s)
- Could run on smaller GPU instances
- Trade-off: Lower quality outputs

---

## Quantization Strategy

### Selected: INT8 (8-bit Integer)

| Quantization | VRAM | Quality Loss | Throughput Impact |
|--------------|------|--------------|-------------------|
| FP16 (none) | 14GB | 0% | Baseline |
| INT8 | 7GB | <1% | +10-15% |
| INT4 (AWQ) | 4GB | 2-5% | +20-25% |
| INT4 (GPTQ) | 4GB | 2-5% | +15-20% |

**Decision:** INT8 provides the best balance of quality preservation and memory efficiency for our use case.

### vLLM Quantization Configuration
```python
# vLLM will use bitsandbytes for INT8
--quantization bitsandbytes
--load-format bitsandbytes
--dtype float16
```

---

## Serving Engine: vLLM

### Why vLLM?

1. **Continuous Batching**
   - Dynamically batches incoming requests
   - Maximizes GPU utilization
   - Reduces average latency under load

2. **PagedAttention**
   - Efficient KV cache management
   - Supports longer context lengths
   - Reduces memory fragmentation

3. **OpenAI-Compatible API**
   - Drop-in replacement for OpenAI API
   - Simplifies client integration
   - Supports streaming responses

4. **Production Ready**
   - Battle-tested at scale
   - Active development
   - Excellent documentation

### Comparison with Alternatives

| Feature | vLLM | TGI | SGLang | Ollama |
|---------|------|-----|--------|--------|
| Continuous Batching | Yes | Yes | Yes | No |
| OpenAI API | Yes | Partial | Yes | Yes |
| Quantization | Yes | Yes | Yes | Yes |
| Production Ready | Yes | Yes | Beta | Dev |
| Kubernetes Support | Excellent | Good | Good | Fair |

---

## GPU Instance Selection

### Primary: g5.xlarge (NVIDIA A10G)

| Specification | Value |
|--------------|-------|
| GPU | 1x NVIDIA A10G |
| VRAM | 24 GB GDDR6 |
| vCPU | 4 |
| Memory | 16 GB |
| Network | Up to 10 Gbps |
| On-Demand Price | $1.006/hour |
| Spot Price | $0.40-0.60/hour |

### Why A10G?

1. **VRAM Capacity**
   - 24GB fits Mistral 7B INT8 (7GB) + KV cache (up to 15GB)
   - Room for batch processing

2. **Cost Efficiency**
   - Best price/performance for 7B models
   - 50-60% savings with spot instances

3. **Availability**
   - Good spot availability in us-east-1
   - Part of g5 family (newer, efficient)

### Alternative Comparison

| Instance | GPU | VRAM | On-Demand | Spot | Use Case |
|----------|-----|------|-----------|------|----------|
| g5.xlarge | A10G | 24GB | $1.006 | $0.40 | Our choice |
| g5.2xlarge | A10G | 24GB | $1.212 | $0.50 | More CPU needed |
| g4dn.xlarge | T4 | 16GB | $0.526 | $0.16 | Smaller models |
| p3.2xlarge | V100 | 16GB | $3.06 | $0.92 | Legacy, expensive |

---

## Infrastructure Requirements Summary

### Minimum Configuration (Development)
```yaml
GPU Nodes:
  type: g5.xlarge
  min: 0
  max: 1
  spot: true

System Nodes:
  type: t3.medium
  min: 1
  max: 2
  spot: false

Model: mistralai/Mistral-7B-Instruct-v0.2
Quantization: INT8
Max Tokens: 4096
```

### Production Configuration (Reference)
```yaml
GPU Nodes:
  type: g5.xlarge
  min: 1
  max: 4
  spot: true (with on-demand fallback)

System Nodes:
  type: t3.large
  min: 2
  max: 4
  spot: false

Model: mistralai/Mistral-7B-Instruct-v0.2
Quantization: INT8
Max Tokens: 8192
```

---

## Expected Performance Metrics

Based on A10G + Mistral 7B INT8 + vLLM:

| Metric | Expected Value | Notes |
|--------|---------------|-------|
| Tokens/s (single request) | 35-45 | Depends on prompt length |
| Tokens/s (batched) | 100-150 | With continuous batching |
| Time to First Token | 100-200ms | Cold: 2-5s (model load) |
| Requests/s | 8-15 | Depends on output length |
| GPU Utilization | 60-85% | Under load |
| GPU Memory Usage | 15-20GB | Model + KV cache |

---

## Model Loading Configuration

### vLLM Server Arguments
```bash
python -m vllm.entrypoints.openai.api_server \
    --model mistralai/Mistral-7B-Instruct-v0.2 \
    --quantization bitsandbytes \
    --dtype float16 \
    --max-model-len 4096 \
    --gpu-memory-utilization 0.9 \
    --max-num-batched-tokens 8192 \
    --max-num-seqs 64 \
    --port 8000 \
    --host 0.0.0.0
```

### Environment Variables
```bash
HF_TOKEN=<required for gated models>
CUDA_VISIBLE_DEVICES=0
NCCL_DEBUG=WARN
```

---

## References

- Mistral AI: https://mistral.ai/
- vLLM Performance: https://blog.vllm.ai/
- AWS g5 Instances: https://aws.amazon.com/ec2/instance-types/g5/
- HuggingFace Model Card: https://huggingface.co/mistralai/Mistral-7B-Instruct-v0.2
```

**Validation:**
- File exists at `docs/02-model-selection.md`
- Contains model comparison table
- Contains GPU instance justification
- Contains vLLM configuration

---

### Step 4: Create LLM Design Patterns Document (Component 3)

Create `docs/03-llm-patterns.md`:

```markdown
# 03 - LLM Design Patterns Selection and Analysis

## Selected Patterns

For this project, we implement the following patterns:

1. **Primary:** Batching Pattern with Continuous Batching (vLLM native)
2. **Secondary:** Request Routing Pattern (for future multi-model support)

---

## Pattern 1: Continuous Batching Pattern

### Description

Continuous batching (also called "iteration-level batching") is a technique where new requests can join an ongoing batch at any point during generation, rather than waiting for the current batch to complete.

### How It Works

```mermaid
sequenceDiagram
    participant C1 as Client 1
    participant C2 as Client 2
    participant C3 as Client 3
    participant S as vLLM Server
    participant G as GPU

    C1->>S: Request (prompt: 50 tokens)
    S->>G: Start batch [C1]
    Note over G: Generating tokens...
    C2->>S: Request (prompt: 30 tokens)
    S->>G: Add to batch [C1, C2]
    Note over G: Continue generating...
    G-->>S: C1 complete (100 tokens)
    S-->>C1: Response
    C3->>S: Request (prompt: 40 tokens)
    S->>G: Continue batch [C2, C3]
    Note over G: Continue generating...
    G-->>S: C2 complete (80 tokens)
    S-->>C2: Response
    G-->>S: C3 complete (60 tokens)
    S-->>C3: Response
```

### Implementation in vLLM

vLLM implements continuous batching natively through:

1. **PagedAttention:** Efficient KV cache management allowing dynamic batch sizes
2. **Iteration-level scheduling:** Requests join/leave batches at token boundaries
3. **Memory optimization:** Only allocates memory for active sequences

### Configuration Parameters

```yaml
# vLLM continuous batching settings
max-num-batched-tokens: 8192  # Max tokens in a single batch
max-num-seqs: 64              # Max concurrent sequences
scheduling-policy: fcfs       # First-come-first-serve
```

### Trade-offs

| Advantage | Disadvantage |
|-----------|--------------|
| Higher throughput (2-3x) | Slightly higher per-request latency |
| Better GPU utilization | More complex memory management |
| Lower average wait time | Requires PagedAttention support |
| Efficient under variable load | Cold start for first request |

### Impact on Kubernetes Autoscaling

1. **HPA Configuration:**
   - Scale based on GPU utilization, not request count
   - Higher threshold (70-80%) since batching improves efficiency
   - Longer stabilization window (batching smooths load)

2. **Resource Requests:**
   - Request full GPU memory (24GB for A10G)
   - Memory scales with `max-num-batched-tokens`

3. **Scaling Behavior:**
   - Fewer pods needed due to batching efficiency
   - Scale up when batch queue depth increases
   - Scale down when GPU utilization drops

---

## Pattern 2: Request Routing Pattern (Inference Router)

### Description

Route requests to different models/deployments based on request characteristics (complexity, length, urgency).

### Architecture Diagram

```mermaid
flowchart TD
    A[Client Request] --> B[API Gateway]
    B --> C{Request Classifier}
    C -->|Simple/Short| D[Small Model<br/>Gemma 2B]
    C -->|Complex/Long| E[Large Model<br/>Mistral 7B]
    C -->|Specialized| F[Domain Model]
    D --> G[Response]
    E --> G
    F --> G
```

### Implementation Considerations

For this project, we prepare the infrastructure for routing but deploy a single model:

```yaml
# Future routing configuration (not implemented in MVP)
routing:
  enabled: false  # Set to true for multi-model
  rules:
    - condition: "prompt_tokens < 50"
      target: "gemma-2b"
    - condition: "prompt_tokens >= 50"
      target: "mistral-7b"
```

### Trade-offs

| Advantage | Disadvantage |
|-----------|--------------|
| Cost optimization (use smaller models when possible) | Additional complexity |
| Latency optimization (fast response for simple queries) | Requires request analysis |
| Resource efficiency | Multiple deployments to manage |
| Graceful degradation | Routing logic overhead |

### Impact on Kubernetes Autoscaling

1. **Multiple HPAs:** Each model deployment has its own HPA
2. **Differentiated Scaling:** Small model scales more aggressively
3. **Cost Savings:** Small model pods are cheaper to scale

---

## Pattern 3: Guardrail Pattern (Optional Enhancement)

### Description

Add input/output validation to ensure safe and appropriate model responses.

### Architecture

```mermaid
flowchart LR
    A[Request] --> B[Input Guardrail]
    B -->|Valid| C[LLM]
    B -->|Invalid| D[Reject Response]
    C --> E[Output Guardrail]
    E -->|Safe| F[Response]
    E -->|Unsafe| G[Filtered Response]
```

### Implementation Status

**Not implemented in MVP** - Can be added via:
- NVIDIA NeMo Guardrails
- Custom FastAPI middleware
- Dedicated guardrail service

---

## Optimization Strategies Summary

### Latency Optimization
1. Continuous batching reduces queue wait times
2. INT8 quantization speeds up inference
3. GPU memory pre-allocation avoids fragmentation
4. Streaming responses for perceived latency

### Throughput Optimization
1. Continuous batching maximizes GPU utilization
2. Aggressive batching parameters (`max-num-seqs: 64`)
3. Efficient KV cache management (PagedAttention)
4. Multiple workers for parallel processing

### Cost Optimization
1. Spot instances (50-60% savings)
2. Scale-to-zero GPU nodes
3. INT8 quantization (smaller model, faster inference)
4. Efficient batching (fewer pods needed)
5. Future: Request routing to smaller models

---

## Pattern Selection Justification Matrix

| Criterion | Continuous Batching | Request Routing | Guardrails |
|-----------|:------------------:|:---------------:|:----------:|
| MVP Priority | High | Low | Low |
| Implementation Complexity | Native (vLLM) | Medium | Medium |
| Cost Impact | High (positive) | Medium (positive) | Low |
| Latency Impact | Medium (positive) | Low | Negative |
| Required for Project | Yes | No | No |

---

## Implementation Checklist

### Continuous Batching (Implemented)
- [x] vLLM server with continuous batching enabled
- [x] Optimized batch parameters
- [x] PagedAttention enabled
- [x] GPU memory utilization configured
- [ ] Batch metrics exposed to Prometheus

### Request Routing (Future)
- [ ] Gateway routing logic
- [ ] Multiple model deployments
- [ ] Request classification
- [ ] Routing metrics

### Guardrails (Future)
- [ ] Input validation middleware
- [ ] Output filtering
- [ ] Logging and alerting

---

## References

- vLLM Continuous Batching: https://docs.vllm.ai/en/latest/serving/engine_args.html
- PagedAttention Paper: https://arxiv.org/abs/2309.06180
- LLM Inference Patterns: https://www.anyscale.com/blog/continuous-batching-llm-inference
```

**Validation:**
- File exists at `docs/03-llm-patterns.md`
- Contains Mermaid diagrams
- Contains trade-offs analysis
- Contains Kubernetes autoscaling implications

---

### Step 5: Create Setup Validation Script

Create `scripts/setup.sh`:

```bash
#!/bin/bash

# =============================================================================
# LLM Autoscaling EKS Project - Setup Validation Script
# =============================================================================
# This script validates that all required tools are installed and configured
# =============================================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "=============================================="
echo "LLM Autoscaling EKS - Environment Validation"
echo "=============================================="
echo ""

# Track validation status
ERRORS=0

# Function to check if command exists
check_command() {
    local cmd=$1
    local min_version=$2
    local install_hint=$3

    if command -v "$cmd" &> /dev/null; then
        local version=$($cmd --version 2>&1 | head -1)
        echo -e "${GREEN}✓${NC} $cmd is installed: $version"
        return 0
    else
        echo -e "${RED}✗${NC} $cmd is NOT installed"
        echo -e "  ${YELLOW}Install hint:${NC} $install_hint"
        ((ERRORS++))
        return 1
    fi
}

# Function to check AWS configuration
check_aws_config() {
    echo ""
    echo "Checking AWS Configuration..."
    echo "-----------------------------"

    if aws sts get-caller-identity &> /dev/null; then
        local account=$(aws sts get-caller-identity --query Account --output text)
        local arn=$(aws sts get-caller-identity --query Arn --output text)
        echo -e "${GREEN}✓${NC} AWS CLI is configured"
        echo "  Account: $account"
        echo "  ARN: $arn"

        # Check default region
        local region=$(aws configure get region 2>/dev/null || echo "not set")
        if [ "$region" == "not set" ]; then
            echo -e "${YELLOW}⚠${NC} Default region not set. Will need to specify region explicitly."
        else
            echo "  Region: $region"
        fi
    else
        echo -e "${RED}✗${NC} AWS CLI is not configured or credentials are invalid"
        echo ""
        echo -e "  ${YELLOW}To configure AWS CLI:${NC}"
        echo "  1. Go to AWS Console → IAM → Users → Your User → Security Credentials"
        echo "  2. Create Access Key (select 'Command Line Interface')"
        echo "  3. Run: aws configure"
        echo "     - Enter your Access Key ID"
        echo "     - Enter your Secret Access Key"
        echo "     - Default region: us-east-1"
        echo "     - Default output: json"
        echo ""
        ((ERRORS++))
    fi
}

# Check required tools
echo "Checking Required Tools..."
echo "--------------------------"

check_command "aws" "2.0" "https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html"
check_command "terraform" "1.5" "https://developer.hashicorp.com/terraform/downloads"
check_command "kubectl" "1.28" "https://kubernetes.io/docs/tasks/tools/"
check_command "helm" "3.0" "https://helm.sh/docs/intro/install/"
check_command "docker" "20.0" "https://docs.docker.com/get-docker/"
check_command "git" "2.0" "https://git-scm.com/downloads"

# Check optional tools
echo ""
echo "Checking Optional Tools..."
echo "--------------------------"
check_command "jq" "" "https://stedolan.github.io/jq/download/" || true
check_command "yq" "" "https://github.com/mikefarah/yq#install" || true

# Check AWS configuration
check_aws_config

# Check Docker daemon
echo ""
echo "Checking Docker Daemon..."
echo "-------------------------"
if docker info &> /dev/null; then
    echo -e "${GREEN}✓${NC} Docker daemon is running"
else
    echo -e "${YELLOW}⚠${NC} Docker daemon is not running (required for building images)"
fi

# Check project structure
echo ""
echo "Checking Project Structure..."
echo "-----------------------------"
REQUIRED_DIRS=(
    "docs"
    "infrastructure/terraform"
    "docker/llm-server"
    "docker/api-gateway"
    "kubernetes/base"
    "kubernetes/llm"
    "helm/llm-api"
    "scripts"
)

for dir in "${REQUIRED_DIRS[@]}"; do
    if [ -d "$dir" ]; then
        echo -e "${GREEN}✓${NC} Directory exists: $dir"
    else
        echo -e "${RED}✗${NC} Missing directory: $dir"
        ((ERRORS++))
    fi
done

# Summary
echo ""
echo "=============================================="
echo "Validation Summary"
echo "=============================================="

if [ $ERRORS -eq 0 ]; then
    echo -e "${GREEN}All checks passed!${NC} You are ready to proceed."
    echo ""
    echo "Next steps:"
    echo "1. Review docs/01-case-definition.md"
    echo "2. Review docs/02-model-selection.md"
    echo "3. Proceed to Prompt 02: Terraform VPC Configuration"
else
    echo -e "${RED}$ERRORS error(s) found.${NC} Please fix the issues above before proceeding."
    exit 1
fi

echo ""
echo "Environment Information:"
echo "------------------------"
echo "Date: $(date)"
echo "Working Directory: $(pwd)"
echo "User: $(whoami)"
if command -v terraform &> /dev/null; then
    echo "Terraform Version: $(terraform version | head -1)"
fi
if command -v kubectl &> /dev/null; then
    echo "Kubectl Version: $(kubectl version --client --short 2>/dev/null || kubectl version --client | head -1)"
fi
```

**Validation:**
```bash
chmod +x scripts/setup.sh
./scripts/setup.sh
```

---

### Step 6: Create Deployment Log

Create `docs/deployment-log.md`:

```markdown
# Deployment Log

This document tracks all deployment activities, changes, and issues encountered during the project implementation.

---

## Project Initialization

**Date:** [TIMESTAMP]
**Prompt:** 01 - Project Initialization

### Actions Completed
- [ ] Created project folder structure
- [ ] Created docs/01-case-definition.md
- [ ] Created docs/02-model-selection.md
- [ ] Created docs/03-llm-patterns.md
- [ ] Created scripts/setup.sh
- [ ] Validated environment

### Environment Information
```
AWS Account: [TO BE FILLED]
AWS Region: us-east-1
Terraform Version: [TO BE FILLED]
kubectl Version: [TO BE FILLED]
```

### Issues Encountered
[None yet / List any issues]

### Notes
[Additional notes]

---

## Infrastructure Deployment

**Date:** [TO BE FILLED]
**Prompt:** 05 - Deploy AWS Infrastructure

### Resources Created
[To be filled after deployment]

### Costs Incurred
[To be tracked]

---

## Application Deployment

**Date:** [TO BE FILLED]
**Prompt:** 12 - Deploy LLM Application

### Deployment Status
[To be filled]

### Performance Metrics
[To be filled after testing]

---

## Cleanup

**Date:** [TO BE FILLED]
**Prompt:** 24 - Execute Cleanup

### Resources Destroyed
[To be filled]

### Final Cost Summary
[To be filled]
```

**Validation:**
- File exists at `docs/deployment-log.md`
- Template is ready for updates

---

## Validation Checklist

After completing this prompt, verify:

- [ ] All directories exist (run `find . -type d` to verify)
- [ ] `docs/01-case-definition.md` exists and contains KPIs
- [ ] `docs/02-model-selection.md` exists and contains model justification
- [ ] `docs/03-llm-patterns.md` exists and contains pattern analysis
- [ ] `scripts/setup.sh` exists and is executable
- [ ] `docs/deployment-log.md` exists
- [ ] `scripts/setup.sh` runs without errors (or documents what needs to be installed)

### Verification Commands

```bash
# Check all documentation files exist
ls -la docs/*.md

# Check script is executable
ls -la scripts/setup.sh

# Run setup validation
./scripts/setup.sh

# Count lines in documentation
wc -l docs/*.md
```

---

## Deliverables

After this prompt, the following files should exist:

| File | Purpose | Status |
|------|---------|--------|
| `docs/01-case-definition.md` | Project KPIs and requirements | Created |
| `docs/02-model-selection.md` | Model and infrastructure choices | Created |
| `docs/03-llm-patterns.md` | Design patterns analysis | Created |
| `docs/deployment-log.md` | Deployment tracking | Created |
| `scripts/setup.sh` | Environment validation | Created |

---

## Next Steps

Proceed to **Prompt 02: Terraform VPC and Networking Configuration**

The next prompt will:
1. Create Terraform configuration for AWS VPC
2. Define networking components (subnets, NAT gateway)
3. Prepare foundation for EKS cluster
