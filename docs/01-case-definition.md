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
