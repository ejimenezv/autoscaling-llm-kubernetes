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

### EKS Addons

| Addon | Purpose | Notes |
|-------|---------|-------|
| vpc-cni | Pod networking | Prefix delegation enabled |
| coredns | DNS resolution | Cluster DNS |
| kube-proxy | Service routing | Network proxy |
| aws-ebs-csi-driver | EBS volumes | Persistent storage |

### Estimated Monthly Costs (EKS)

| Component | Cost/Hour | Hours/Month | Monthly Cost |
|-----------|-----------|-------------|--------------|
| EKS Control Plane | $0.10 | 720 | $72.00 |
| System Node (t3.medium) | $0.0416 | 720 | $29.95 |
| GPU Node (g5.xlarge Spot) | $0.50 | Variable | Variable |

**Minimum Monthly Cost (no GPU):** ~$102
**With GPU 8 hours/day:** ~$222

---

## Component Architecture

*To be added in subsequent prompts:*
- Application Architecture
- Observability Architecture

---

## DNS and SSL Architecture

### Certificate Flow

```mermaid
sequenceDiagram
    participant TF as Terraform
    participant ACM as AWS ACM
    participant R53 as Route53
    participant DNS as DNS System

    TF->>ACM: Request Certificate
    ACM->>TF: Return CNAME validation
    TF->>R53: Create validation record
    R53->>DNS: Propagate record
    DNS->>ACM: Validate ownership
    ACM->>TF: Certificate Issued
```

### Domain Configuration

| Domain | Purpose | Certificate |
|--------|---------|-------------|
| llm-api.enjimenez.com | LLM API endpoint | ACM validated |
| grafana.enjimenez.com | Monitoring dashboard | ACM validated |

### Container Registry

| Repository | Purpose | Lifecycle |
|------------|---------|-----------|
| llm-eks/llm-server | vLLM container | Keep last 5 |
| llm-eks/api-gateway | FastAPI gateway | Keep last 5 |

---

## Complete Architecture Diagram

```mermaid
flowchart TB
    subgraph Internet
        User((User))
    end

    subgraph AWS["AWS Cloud (us-east-1)"]
        R53["Route53<br/>llm-api.enjimenez.com"]
        ACM["ACM Certificate"]

        subgraph VPC["VPC (10.0.0.0/16)"]
            subgraph Public["Public Subnets"]
                ALB["Application<br/>Load Balancer"]
                NAT["NAT Gateway"]
            end

            subgraph Private["Private Subnets"]
                subgraph EKS["EKS Cluster"]
                    subgraph System["System Nodes"]
                        ALBC["ALB Controller"]
                        ExtDNS["External DNS"]
                        CA["Cluster Autoscaler"]
                        Prom["Prometheus"]
                        Graf["Grafana"]
                    end

                    subgraph GPU["GPU Nodes (Spot)"]
                        VLLM["vLLM Server<br/>Mistral 7B"]
                    end

                    GW["API Gateway"]
                end
            end
        end

        ECR["ECR<br/>Container Registry"]
    end

    User --> R53
    R53 --> ALB
    ALB --> GW
    GW --> VLLM
    ACM -.-> ALB
    ECR -.-> VLLM
    ECR -.-> GW
    ExtDNS --> R53
    ALBC --> ALB
    CA --> GPU
```

---

## Resource Summary

### Total Terraform Resources

| Category | Count | Key Resources |
|----------|-------|---------------|
| Networking | ~15 | VPC, Subnets, NAT, IGW, Routes |
| EKS | ~20 | Cluster, Node Groups, Addons, OIDC |
| IAM | ~15 | Roles, Policies, Attachments |
| DNS/SSL | ~6 | ACM Certs, Route53 Records |
| ECR | ~4 | Repositories, Lifecycle Policies |
| Helm | ~4 | ALB Controller, External DNS, etc. |
| **Total** | **~64** | |
