# LLM Autoscaling on AWS EKS - Execution Prompts Overview

## Project Summary

This document series provides sequential prompts for implementing an autoscaling LLM API on AWS EKS. Each prompt is self-contained with full context, execution steps, and validation procedures.

**Project:** Autoscaling LLM API on AWS EKS
**Domain:** enjimenez.com (subdomains available)
**Cloud Provider:** AWS (EKS)
**Infrastructure as Code:** Terraform
**Goal:** Complete implementation with minimum cost

---

## Prompt Execution Order

| # | Prompt File | Description | Estimated Time |
|---|------------|-------------|----------------|
| 01 | `01-project-initialization.md` | Project structure and foundational docs | 45 min |
| 02 | `02-terraform-vpc-networking.md` | VPC and networking configuration | 30 min |
| 03 | `03-terraform-eks-cluster.md` | EKS cluster configuration | 30 min |
| 04 | `04-terraform-dns-ssl.md` | Route53 and ACM certificates | 20 min |
| 05 | `05-deploy-aws-infrastructure.md` | Apply Terraform and deploy infrastructure | 30-45 min |
| 06 | `06-install-cluster-components.md` | GPU Operator and cluster addons | 20 min |
| 07 | `07-create-docker-images.md` | Dockerfiles for LLM server and gateway | 30 min |
| 08 | `08-setup-ecr-push-images.md` | ECR repositories and image push | 20 min |
| 09 | `09-kubernetes-manifests.md` | K8s manifests for LLM deployment | 30 min |
| 10 | `10-ingress-external-access.md` | ALB Ingress and external DNS | 20 min |
| 11 | `11-helm-chart-creation.md` | Helm chart packaging | 30 min |
| 12 | `12-deploy-llm-application.md` | Deploy LLM to EKS | 30-60 min |
| 13 | `13-validate-api-functionality.md` | API testing and validation | 20 min |
| 14 | `14-setup-monitoring-stack.md` | Prometheus and Grafana | 30 min |
| 15 | `15-configure-alerting.md` | Alert rules configuration | 20 min |
| 16 | `16-load-testing-suite.md` | Locust load testing setup | 30 min |
| 17 | `17-validate-autoscaling.md` | Autoscaling behavior validation | 45 min |
| 18 | `18-cost-analysis.md` | Cost analysis and optimization | 30 min |
| 19 | `19-cicd-pipeline.md` | GitHub Actions CI/CD | 30 min |
| 20 | `20-user-guide.md` | User documentation | 30 min |
| 21 | `21-admin-guide.md` | Administrator documentation | 30 min |
| 22 | `22-final-report.md` | Comprehensive final report | 45 min |
| 23 | `23-cleanup-preparation.md` | Cleanup scripts and procedures | 20 min |
| 24 | `24-execute-cleanup.md` | Resource destruction | 30 min |

**Total Estimated Time:** 10-12 hours

---

## Project Folder Structure

```
autoscaling-llm-kubernetes/
├── docs/
│   ├── 01-case-definition.md
│   ├── 02-model-selection.md
│   ├── 03-llm-patterns.md
│   ├── 04-architecture.md
│   ├── 05-cost-analysis.md
│   ├── 06-observability.md
│   ├── 07-user-guide.md
│   ├── 08-admin-guide.md
│   ├── 09-final-report.md
│   ├── deployment-log.md
│   └── runbooks/
├── infrastructure/
│   └── terraform/
│       ├── main.tf
│       ├── versions.tf
│       ├── variables.tf
│       ├── outputs.tf
│       ├── vpc.tf
│       ├── eks.tf
│       ├── iam.tf
│       ├── node-groups.tf
│       ├── addons.tf
│       ├── route53.tf
│       ├── ecr.tf
│       └── alb.tf
├── docker/
│   ├── llm-server/
│   │   └── Dockerfile
│   └── api-gateway/
│       ├── Dockerfile
│       ├── requirements.txt
│       └── app/
│           └── main.py
├── kubernetes/
│   ├── base/
│   │   ├── namespace.yaml
│   │   ├── configmaps.yaml
│   │   └── secrets.yaml
│   ├── llm/
│   │   ├── deployment.yaml
│   │   ├── service.yaml
│   │   ├── hpa.yaml
│   │   └── pdb.yaml
│   ├── gateway/
│   │   ├── deployment.yaml
│   │   └── service.yaml
│   ├── ingress/
│   │   └── ingress.yaml
│   ├── monitoring/
│   │   ├── prometheus-values.yaml
│   │   ├── alerting-rules.yaml
│   │   └── grafana-dashboards/
│   └── gpu-operator/
│       └── values.yaml
├── helm/
│   └── llm-api/
│       ├── Chart.yaml
│       ├── values.yaml
│       ├── values-dev.yaml
│       └── templates/
├── ci-cd/
│   └── .github/
│       └── workflows/
│           ├── ci.yaml
│           ├── deploy.yaml
│           └── load-test.yaml
├── load-tests/
│   ├── locust/
│   │   ├── locustfile.py
│   │   └── Dockerfile
│   └── results/
├── scripts/
│   ├── setup.sh
│   ├── validate-cluster.sh
│   ├── build-images.sh
│   ├── push-images.sh
│   ├── test-api.sh
│   ├── cleanup.sh
│   └── verify-cleanup.sh
├── examples/
│   ├── python/
│   │   └── client.py
│   └── javascript/
│       └── client.js
└── prompts/
    ├── 00-overview.md
    ├── 01-project-initialization.md
    └── ... (all prompt files)
```

---

## Prerequisites

Before starting prompt execution, ensure the following tools are installed:

- **AWS CLI** v2.x - Installed (will be configured in Prompt 01)
- **Terraform** v1.5+ - Infrastructure as Code
- **kubectl** v1.28+ - Kubernetes CLI
- **Helm** v3.x - Kubernetes package manager
- **Docker** - Container building
- **Git** - Version control

### AWS Account Setup (Included in Prompt 01)

**Prompt 01 includes detailed steps for AWS CLI configuration:**

1. **Create AWS Access Keys:**
   - Log into AWS Console → IAM → Users → Your User → Security Credentials
   - Create Access Key (select "Command Line Interface")
   - Save the Access Key ID and Secret Access Key

2. **Configure AWS CLI:**
   ```bash
   aws configure
   # Enter: Access Key ID, Secret Access Key, us-east-1, json
   ```

3. **Verify Connection:**
   ```bash
   aws sts get-caller-identity
   ```

4. **Required Permissions:** AdministratorAccess (or specific EKS, EC2, VPC, IAM, ECR, Route53, ACM permissions)

---

## Cost Considerations

**Estimated Costs (per hour when fully running):**
- EKS Control Plane: $0.10
- NAT Gateway: ~$0.045
- System Nodes (t3.medium x2): ~$0.083
- GPU Node (g5.xlarge Spot): ~$0.40-0.60
- ALB: ~$0.0225

**Cost Saving Strategies Applied:**
1. Spot instances for GPU nodes (50-60% savings)
2. Scale-to-zero for GPU nodes when idle
3. Single NAT Gateway (instead of per-AZ)
4. Minimal CloudWatch logging
5. INT8 quantization for smaller model footprint

**Important:** Destroy all resources after testing using Prompt 24 to avoid ongoing charges.

---

## How to Use These Prompts

1. Open each prompt file in sequence
2. Copy the entire content (or reference the file) to a new Claude Code session
3. Execute the instructions in the prompt
4. Validate all steps before proceeding to the next prompt
5. Document any deviations or issues in `docs/deployment-log.md`

Each prompt includes:
- **Context:** Background information and references to previous work
- **Objectives:** Clear goals for this prompt
- **Prerequisites:** What must be completed before this prompt
- **Actions:** Step-by-step instructions with code
- **Validation:** How to verify the work is correct
- **Deliverables:** Files/artifacts created
- **Next Steps:** What comes after this prompt

---

## Project Requirements Reference

This project implements all 12 components from `Proyecto2_LLM_Autoscalable_Kubernetes.md`:

1. **Case Definition** - KPIs: Tokens/s, Latency P50/P90/P99, GPU Util, Throughput, Cost
2. **Model Selection** - Mistral 7B with INT8 quantization on vLLM
3. **LLM Design Pattern** - Continuous Batching Pattern
4. **Docker/Containerization** - Multi-stage, GPU-enabled, security-scanned
5. **Kubernetes Orchestration** - Deployments, GPU pods, probes, ingress
6. **Architecture** - GPU node pool, HPA, VPA, metrics server
7. **Serving Pipeline** - Request → Ingress → Gateway → vLLM → Response
8. **GPU Infrastructure** - g5.xlarge (A10G), DCGM metrics, autoscaling
9. **CI/CD** - GitHub Actions with Helm deployment
10. **Cost Optimization** - Spot instances, scale-to-zero, quantization
11. **Observability** - Prometheus, Grafana, alerting
12. **Documentation** - User Guide, Admin Guide, Final Report
