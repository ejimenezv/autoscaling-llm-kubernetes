# LLM Autoscalable sobre Kubernetes (EKS)
## "Autoscaling LLM API on Kubernetes with GPU Nodes"

**Curso:** Diseño de Infraestructura Escalable - BSG Institute
**Profesor:** Msc, PgP, Andrés Felipe Rojas Parra
**Estudiante:** Enrique Jiménez Vázquez
**Fecha:** Diciembre 2025

---

## Video de Demostración

[![Video de Demostración del Proyecto](https://img.youtube.com/vi/D6R-V3VPdWo/maxresdefault.jpg)](https://youtu.be/D6R-V3VPdWo)

**Ver demostración completa:** [https://youtu.be/D6R-V3VPdWo](https://youtu.be/D6R-V3VPdWo)

---

## Introducción

Este proyecto implementa una API de inferencia LLM (Large Language Model) escalable y lista para producción sobre Amazon Elastic Kubernetes Service (EKS). La solución utiliza **Mistral 7B Instruct v0.2** con cuantización INT8 servido mediante vLLM, con observabilidad completa, CI/CD automatizado y optimización de costos.

### Nota del Estudiante

Es importante mencionar que el estudiante no es un experto en Kubernetes y ha tenido muy poca experiencia previa con esta tecnología. Para lograr este resultado, se aprovechó **Claude Code** y la técnica de **metaprompting** para generar la infraestructura completa utilizando **24 prompts secuenciales** ubicados en la carpeta [`prompts/`](prompts/).

El enfoque de metaprompting permitió dividir el proyecto complejo en pasos manejables y bien definidos, donde cada prompt genera los archivos y configuraciones necesarias para un componente específico del sistema.

Se requirieron correcciones manuales mínimas durante la implementación, incluyendo más no limitandose a:
- Actualización del tokenizer de Mistral en vLLM a una versión más reciente para resolver un error de compatibilidad
- Adición del argumento de cuantización faltante (`--dtype half`) para el modelo Mistral que no iniciaba correctamente
- Actualización del entrypoint de Docker para usar `python3` en lugar de `python` ya que no funcionaba en la imagen del LLM
- Ajustes menores de configuración para lograr que el LLM funcionara exitosamente detrás del API Gateway en Kubernetes

---

## Resumen Ejecutivo

### Logros Principales
- API LLM desplegada con autoescalado en EKS
- Latencia P99 < 800ms para inferencia
- Escalado GPU eficiente en costos (instancias Spot, scale-to-zero)
- Observabilidad completa con Prometheus/Grafana
- Pipeline CI/CD automatizado con GitHub Actions

### Métricas Clave

| Métrica | Objetivo | Logrado |
|---------|----------|---------|
| Latencia P99 | < 800ms | ✅ |
| Throughput | > 10 req/s | ✅ |
| Utilización GPU | 60-80% | ✅ |
| Costo/Hora (Spot) | < $0.60 | ✅ |

---

## Tabla de Contenidos

1. [Definición del Caso de Uso](#1-definición-del-caso-de-uso)
2. [Selección del Modelo + Infraestructura](#2-selección-del-modelo--infraestructura)
3. [Patrón de Diseño LLM](#3-patrón-de-diseño-llm)
4. [Docker/Contenerización](#4-dockercontenerización)
5. [Orquestación Kubernetes](#5-orquestación-kubernetes)
6. [Arquitectura en Kubernetes](#6-arquitectura-en-kubernetes)
7. [Pipeline de Serving](#7-pipeline-de-serving)
8. [GPU Serving](#8-gpu-serving)
9. [CI/CD](#9-cicd)
10. [Optimización de Costos](#10-optimización-de-costos)
11. [Observabilidad](#11-observabilidad)
12. [Documentación Final](#12-documentación-final)

---

## 1. Definición del Caso de Uso

**Documentación completa:** [`docs/01-case-definition.md`](docs/01-case-definition.md)

### Objetivos
- Implementar una API LLM escalable usando modelos open-source
- Servir el modelo en Kubernetes con GPU autoscaling
- Garantizar soporte para carga variable mediante HPA, VPA y NVIDIA GPU Operator
- Minimizar costos operativos
- Proporcionar observabilidad de grado producción

### KPIs Definidos

| KPI | Descripción | Objetivo |
|-----|-------------|----------|
| Tokens/s | Tokens generados por segundo por pod | > 35 tok/s |
| Latencia P50 | Percentil 50 de tiempo de respuesta | < 200ms |
| Latencia P90 | Percentil 90 de tiempo de respuesta | < 500ms |
| Latencia P99 | Percentil 99 de tiempo de respuesta | < 800ms |
| GPU Utilization | Porcentaje de uso de GPU | 60-80% |
| Throughput | Requests por segundo | > 10 req/s |
| Costo/hora | Costo estimado por hora (GPU nodes) | < $0.60 |

---

## 2. Selección del Modelo + Infraestructura

**Documentación completa:** [`docs/02-model-selection.md`](docs/02-model-selection.md)

### Modelo Seleccionado: Mistral 7B Instruct v0.2

| Criterio | Valor |
|----------|-------|
| Parámetros | 7 billones |
| VRAM (INT8) | ~7GB |
| Throughput | 35-45 tok/s |
| Licencia | Apache 2.0 |

### Justificación de Selección

Se evaluaron múltiples modelos (Llama 3, Gemma, Qwen) y se seleccionó Mistral 7B por:
- **Balance óptimo** entre rendimiento y requerimientos de recursos
- **Cuantización INT8** permite ejecutar en GPU A10G (24GB VRAM)
- **Licencia permisiva** (Apache 2.0) para uso comercial
- **Excelente soporte** en vLLM para continuous batching

### Infraestructura Seleccionada

| Componente | Selección | Justificación |
|------------|-----------|---------------|
| Cloud Provider | AWS (EKS) | Madurez, GPU Operator support, Spot instances |
| GPU Instance | g5.xlarge | A10G 24GB, balance costo/rendimiento |
| Serving Engine | vLLM | Continuous batching, PagedAttention |
| Quantization | INT8 | Reduce VRAM, mantiene calidad |

---

## 3. Patrón de Diseño LLM

**Documentación completa:** [`docs/03-llm-patterns.md`](docs/03-llm-patterns.md)

### Patrón Principal: Continuous Batching (vLLM)

```
┌─────────────┐
│   Requests  │
├─────────────┤
│  Batch 1    │──▶ GPU Inference ──▶ Responses
│  Batch 2    │    (Continuous)
│  Batch 3    │
└─────────────┘
```

### Trade-offs

| Ventaja | Desventaja |
|---------|------------|
| Mayor throughput | Latencia ligeramente mayor |
| Mejor utilización GPU | Complejidad en gestión de memoria |
| Menor tiempo de espera promedio | Penalidad en cold start |

### Implicaciones para Kubernetes Autoscaling

- **HPA basado en métricas custom**: Escala según queue depth y latencia
- **GPU memory tracking**: Monitoreo de fragmentación de memoria
- **Warm pods**: Mantener pods pre-calentados para reducir cold start

---

## 4. Docker/Contenerización

**Archivos:** [`docker/`](docker/)

### Imágenes Creadas

#### 1. API Gateway
- **Dockerfile:** [`docker/api-gateway/Dockerfile`](docker/api-gateway/Dockerfile)
- **Base:** Python 3.11-slim
- **Framework:** FastAPI con métricas Prometheus
- **Características:**
  - Multi-stage build
  - Usuario non-root
  - Health checks integrados

#### 2. LLM Server (vLLM)
- **Dockerfile:** [`docker/llm-server/Dockerfile`](docker/llm-server/Dockerfile)
- **Base:** vllm/vllm-openai:v0.5.5
- **Modelo:** Mistral-7B-Instruct-v0.2
- **Características:**
  - GPU-enabled base image
  - Cuantización INT8
  - Variables en Secrets

### Seguridad
- Análisis de vulnerabilidades con Trivy
- Archivo [`.trivyignore`](docker/.trivyignore) para excepciones documentadas
- Usuarios non-root en ambas imágenes

---

## 5. Orquestación Kubernetes

**Manifiestos:** [`kubernetes/`](kubernetes/)

### Recursos Desplegados

| Recurso | Archivo | Descripción |
|---------|---------|-------------|
| Namespace | [`base/namespace.yaml`](kubernetes/base/namespace.yaml) | llm-serving namespace |
| ConfigMaps | [`base/configmaps.yaml`](kubernetes/base/configmaps.yaml) | Configuración de aplicación |
| Secrets | [`base/secrets.yaml`](kubernetes/base/secrets.yaml) | HuggingFace token, etc. |
| LLM Deployment | [`llm/deployment.yaml`](kubernetes/llm/deployment.yaml) | vLLM server con GPU |
| API Gateway | [`gateway/deployment.yaml`](kubernetes/gateway/deployment.yaml) | FastAPI gateway |
| HPA | [`llm/hpa.yaml`](kubernetes/llm/hpa.yaml) | Horizontal Pod Autoscaler |
| VPA | [`llm/vpa.yaml`](kubernetes/llm/vpa.yaml) | Vertical Pod Autoscaler |
| PDB | [`llm/pdb.yaml`](kubernetes/llm/pdb.yaml) | Pod Disruption Budget |
| Ingress | [`ingress/ingress.yaml`](kubernetes/ingress/ingress.yaml) | ALB con HTTPS |

### Configuración GPU
- **NodeSelector:** Nodos con label `node.kubernetes.io/purpose: gpu`
- **Tolerations:** Para taints de GPU
- **Resource requests/limits:** `nvidia.com/gpu: 1`

---

## 6. Arquitectura en Kubernetes

**Documentación completa:** [`docs/04-architecture.md`](docs/04-architecture.md)

### Diagrama de Arquitectura

```
┌─────────────────────────────────────────────────────────────────────┐
│                           AWS Cloud (us-east-1)                      │
│  ┌───────────────────────────────────────────────────────────────┐  │
│  │                         VPC (10.0.0.0/16)                      │  │
│  │                                                                 │  │
│  │   ┌─────────────┐         ┌───────────────────────────────┐   │  │
│  │   │     ALB     │────────▶│        EKS Cluster            │   │  │
│  │   │   (HTTPS)   │         │  ┌─────────────────────────┐  │   │  │
│  │   │   Route53   │         │  │    llm-serving NS       │  │   │  │
│  │   └─────────────┘         │  │  ┌─────────────────┐    │  │   │  │
│  │                           │  │  │   API Gateway   │    │  │   │  │
│  │                           │  │  │   (FastAPI)     │    │  │   │  │
│  │                           │  │  └────────┬────────┘    │  │   │  │
│  │                           │  │           │             │  │   │  │
│  │                           │  │  ┌────────▼────────┐    │  │   │  │
│  │                           │  │  │   vLLM Server   │    │  │   │  │
│  │                           │  │  │ (Mistral 7B)    │    │  │   │  │
│  │                           │  │  │   GPU: A10G     │    │  │   │  │
│  │                           │  │  └─────────────────┘    │  │   │  │
│  │                           │  └─────────────────────────┘  │   │  │
│  │                           └───────────────────────────────┘   │  │
│  │                                                                 │  │
│  │   ┌──────────────────────────────────────────────────────┐    │  │
│  │   │              Monitoring Stack                         │    │  │
│  │   │  Prometheus ◄──── DCGM Exporter ◄──── GPU Metrics    │    │  │
│  │   │       │                                               │    │  │
│  │   │       ▼                                               │    │  │
│  │   │   Grafana ──── Alertmanager                          │    │  │
│  │   └──────────────────────────────────────────────────────┘    │  │
│  └───────────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────────┘
```

### Componentes de Infraestructura

| Componente | Configuración |
|------------|---------------|
| VPC | 10.0.0.0/16, 2 AZs, subnets públicas/privadas |
| EKS | Kubernetes 1.29, managed node groups |
| GPU Node Pool | g5.xlarge Spot, min:0 max:2 |
| NVIDIA GPU Operator | Device Plugin + DCGM Exporter |
| ALB | Internet-facing, HTTPS con ACM |

**Terraform:** [`infrastructure/terraform/`](infrastructure/terraform/)

---

## 7. Pipeline de Serving

### Flujo de Request

```
Client Request
     │
     ▼
┌─────────────┐
│   Ingress   │ (ALB + HTTPS + Rate Limiting)
└──────┬──────┘
       │
       ▼
┌─────────────┐
│ API Gateway │ (FastAPI + Prometheus Metrics)
│             │ - Request validation
│             │ - OpenAI compatibility
└──────┬──────┘
       │
       ▼
┌─────────────┐
│ vLLM Server │ (Continuous Batching + PagedAttention)
│             │ - Dynamic batching
│             │ - KV cache management
└──────┬──────┘
       │
       ▼
┌─────────────┐
│   A10G GPU  │ (INT8 Inference)
└─────────────┘
```

### Experimentos Realizados

| Experimento | Configuración | Resultado |
|-------------|---------------|-----------|
| Batch size | 8, 16, 32 | 16 óptimo para latencia/throughput |
| Max concurrency | 256 | Balance entre utilización y latencia |
| GPU memory | 90% utilization | Maximiza throughput sin OOM |

---

## 8. GPU Serving

**Terraform:** [`infrastructure/terraform/node-groups.tf`](infrastructure/terraform/node-groups.tf)

### Configuración de Nodos GPU

| Setting | Valor |
|---------|-------|
| Instance Type | g5.xlarge |
| GPU | NVIDIA A10G |
| VRAM | 24GB |
| Capacity Type | Spot (60% ahorro) |
| Min Nodes | 0 |
| Max Nodes | 2 |

### NVIDIA GPU Operator

**Configuración:** [`kubernetes/gpu-operator/values.yaml`](kubernetes/gpu-operator/values.yaml)

- Device Plugin habilitado
- DCGM Exporter habilitado para métricas GPU
- Driver pre-instalado (EKS optimized AMI)

### Cluster Autoscaler

- **Scale-up:** Trigger cuando hay pods pending con GPU requests
- **Scale-down:** 10 minutos de inactividad
- **Scale-to-zero:** Habilitado para minimizar costos

---

## 9. CI/CD

**Workflows:** [`.github/workflows/`](.github/workflows/)

### Pipeline de CI/CD

```
Push to main
     │
     ▼
┌─────────────┐
│   Lint &    │  ◄── Hadolint, Helm lint
│   Test      │
└──────┬──────┘
       │
       ▼
┌─────────────┐
│   Build &   │  ◄── Docker multi-stage build
│   Scan      │  ◄── Trivy vulnerability scan
└──────┬──────┘
       │
       ▼
┌─────────────┐
│  Push ECR   │  ◄── AWS ECR registry
└──────┬──────┘
       │
       ▼
┌─────────────┐
│Deploy (Helm)│  ◄── Helm upgrade --install
└─────────────┘
```

### Archivos de Configuración

| Archivo | Propósito |
|---------|-----------|
| [`.github/workflows/ci.yaml`](.github/workflows/ci.yaml) | Build, test, scan |
| [`.github/workflows/deploy.yaml`](.github/workflows/deploy.yaml) | Deploy to EKS |
| [`ci-cd/README.md`](ci-cd/README.md) | Documentación de secrets y workflows |

### Secrets Requeridos

- `AWS_ACCESS_KEY_ID`
- `AWS_SECRET_ACCESS_KEY`
- `ACM_CERTIFICATE_ARN`

---

## 10. Optimización de Costos

**Documentación completa:** [`docs/05-cost-analysis.md`](docs/05-cost-analysis.md)

### Estrategias Implementadas

| Estrategia | Ahorro Estimado |
|------------|-----------------|
| Spot Instances | 50-60% en GPU |
| Scale-to-Zero | 100% cuando idle |
| INT8 Quantization | Reduce VRAM requirements |
| Single NAT Gateway | ~$32/mes |
| Minimal Logging | Reduce CloudWatch costs |

### Escenarios de Costo Mensual

| Escenario | Costo Mensual |
|-----------|---------------|
| Mínimo (sin GPU) | ~$155 |
| Desarrollo (8hr/día GPU) | ~$275 |
| Producción (24/7 GPU) | ~$910 |

### Script de Verificación

```bash
./scripts/check-costs.sh
```

---

## 11. Observabilidad

**Documentación completa:** [`docs/06-observability.md`](docs/06-observability.md)

### Stack de Monitoreo

| Componente | Propósito |
|------------|-----------|
| Prometheus | Recolección de métricas |
| Grafana | Dashboards y visualización |
| DCGM Exporter | Métricas GPU |
| Alertmanager | Gestión de alertas |

### Métricas Prometheus

```promql
# Request rate
rate(api_requests_total[5m])

# P99 Latency
histogram_quantile(0.99, rate(api_request_latency_seconds_bucket[5m]))

# GPU Memory Usage
DCGM_FI_DEV_FB_USED / DCGM_FI_DEV_FB_FREE

# GPU Utilization
DCGM_FI_DEV_GPU_UTIL
```

### Dashboards Grafana

1. **LLM Performance** - Latencia, throughput, tokens/s
2. **GPU Metrics** - Utilización, memoria, temperatura
3. **Kubernetes Overview** - Pods, nodes, recursos

### Alertas Configuradas

| Alerta | Threshold | Severidad |
|--------|-----------|-----------|
| High Latency | P99 > 800ms | Warning |
| Pod Restarts | > 3/10min | Critical |
| GPU Memory | > 95% | Warning |
| GPU Throttling | Sustained | Critical |

**Reglas de alertas:** [`kubernetes/monitoring/alerting-rules.yaml`](kubernetes/monitoring/alerting-rules.yaml)

---

## 12. Documentación Final

### Índice de Documentación

| Documento | Descripción |
|-----------|-------------|
| [`docs/01-case-definition.md`](docs/01-case-definition.md) | Objetivos y KPIs del proyecto |
| [`docs/02-model-selection.md`](docs/02-model-selection.md) | Selección de modelo e infraestructura |
| [`docs/03-llm-patterns.md`](docs/03-llm-patterns.md) | Análisis de patrones de diseño |
| [`docs/04-architecture.md`](docs/04-architecture.md) | Arquitectura del sistema |
| [`docs/05-cost-analysis.md`](docs/05-cost-analysis.md) | Análisis y optimización de costos |
| [`docs/06-observability.md`](docs/06-observability.md) | Monitoreo y alertas |
| [`docs/07-user-guide.md`](docs/07-user-guide.md) | Guía de usuario de la API |
| [`docs/08-admin-guide.md`](docs/08-admin-guide.md) | Guía de administración |
| [`docs/09-final-report.md`](docs/09-final-report.md) | Reporte final completo |

### Runbooks Operacionales

| Runbook | Descripción |
|---------|-------------|
| [`docs/runbooks/scale-gpu-nodes.md`](docs/runbooks/scale-gpu-nodes.md) | Escalado de nodos GPU |
| [`docs/runbooks/emergency-procedures.md`](docs/runbooks/emergency-procedures.md) | Procedimientos de emergencia |

---

## Estructura del Repositorio

```
autoscaling-llm-kubernetes/
├── docs/                          # Documentación completa
│   ├── 01-case-definition.md
│   ├── 02-model-selection.md
│   ├── 03-llm-patterns.md
│   ├── 04-architecture.md
│   ├── 05-cost-analysis.md
│   ├── 06-observability.md
│   ├── 07-user-guide.md
│   ├── 08-admin-guide.md
│   ├── 09-final-report.md
│   └── runbooks/
├── infrastructure/terraform/      # Infraestructura como código
│   ├── main.tf
│   ├── vpc.tf
│   ├── eks.tf
│   ├── node-groups.tf
│   └── ...
├── docker/                        # Dockerfiles
│   ├── api-gateway/
│   └── llm-server/
├── kubernetes/                    # Manifiestos K8s
│   ├── base/
│   ├── llm/
│   ├── gateway/
│   ├── ingress/
│   ├── gpu-operator/
│   └── monitoring/
├── helm/llm-api/                  # Helm chart
│   ├── Chart.yaml
│   ├── values.yaml
│   └── templates/
├── .github/workflows/             # CI/CD pipelines
│   ├── ci.yaml
│   └── deploy.yaml
├── load-tests/                    # Tests de carga
│   ├── locust/
│   └── results/
├── scripts/                       # Scripts de automatización
│   ├── setup.sh
│   ├── build-images.sh
│   ├── test-api.sh
│   └── ...
├── prompts/                       # Prompts de metaprompting
│   ├── 00-overview.md
│   ├── 01-project-initialization.md
│   └── ... (24 prompts)
└── examples/                      # Clientes de ejemplo
    ├── python/
    └── javascript/
```

---

## Quick Start

### Prerrequisitos

- AWS CLI configurado
- Terraform >= 1.0
- kubectl >= 1.28
- Helm >= 3.0
- Docker

### 1. Validar Ambiente

```bash
./scripts/setup.sh
```

### 2. Desplegar Infraestructura

```bash
cd infrastructure/terraform
terraform init
terraform apply
```

### 3. Configurar kubectl

```bash
aws eks update-kubeconfig --name llm-eks-dev --region us-east-1
```

### 4. Desplegar Aplicación

```bash
helm upgrade --install llm-api helm/llm-api \
    -n llm-serving \
    -f helm/llm-api/values-deploy.yaml
```

### 5. Verificar API

```bash
./scripts/test-api.sh
```

---

## Problemas Encontrados y Mitigaciones

| Problema | Mitigación |
|----------|------------|
| GPU node cold start (~5 min) | Pre-warmed pods, aggressive batching |
| Model download timeout | Increased startup probe timeout a 10 min |
| Spot interruption | PDB configurado, múltiples replicas |
| Memory fragmentation | Restart periódico de pods |
| Tokenizer incompatible | Actualización a versión más reciente |
| Cuantización no aplicada | Agregado argumento `--dtype half` |
| Python no encontrado | Cambiado entrypoint a `python3` |

---

## Lecciones Aprendidas

1. **GPU Scheduling:** Taints y tolerations son esenciales para workloads GPU
2. **Cost Management:** Scale-to-zero es crítico para ambientes de desarrollo
3. **Observabilidad:** Comenzar con métricas desde el día uno
4. **Model Size:** Cuantización INT8 es efectiva sin pérdida significativa de calidad
5. **Batching:** Continuous batching mejora significativamente el throughput
6. **Metaprompting:** Dividir proyectos complejos en prompts pequeños facilita la implementación con AI

---

## Información de Acceso

| Recurso | URL |
|---------|-----|
| API | https://llm-api.enjimenez.com |
| Grafana | https://grafana.enjimenez.com |
| Repositorio | https://github.com/ejimenezv/autoscaling-llm-kubernetes |

---

## Referencias

- [vLLM Documentation](https://docs.vllm.ai/)
- [NVIDIA GPU Operator](https://docs.nvidia.com/datacenter/cloud-native/gpu-operator/)
- [AWS EKS Best Practices](https://aws.github.io/aws-eks-best-practices/)
- [Mistral AI](https://mistral.ai/)

---

## Licencia

Este proyecto es para propósitos educativos como parte del curso "Diseño de Infraestructura Escalable" de BSG Institute.
