# Baseline Load Test Results

## Test Configuration

### Light Test (Initial Validation)
- **Users:** 5
- **Spawn Rate:** 1/s
- **Duration:** 1 minute
- **Date:** 2025-12-03
- **Target:** https://llm-api.enjimenez.com

## Results Summary

### Throughput
- **Total Requests:** 73
- **Requests/s:** 1.31
- **Failures:** 0 (0%)

### Latency by Endpoint

| Endpoint | Requests | Avg | P50 | P90 | P99 | Max |
|----------|----------|-----|-----|-----|-----|-----|
| `/health` | 23 | 148ms | 99ms | 310ms | 380ms | 380ms |
| `/v1/chat/completions` | 46 | 3,081ms | 3,900ms | 4,000ms | 4,000ms | 4,034ms |
| `/v1/models` | 4 | 99ms | 99ms | 100ms | 100ms | 100ms |
| **Aggregated** | **73** | **1,993ms** | 1,100ms | 4,000ms | 4,000ms | 4,034ms |

### Latency Summary (chat/completions)
| Metric | Value |
|--------|-------|
| Min | 886ms |
| P50 | 3,900ms |
| P90 | 4,000ms |
| P99 | 4,000ms |
| Max | 4,034ms |

## Observations

1. **API Stability:** 0% failure rate indicates stable API under light load
2. **Health Endpoint:** Fast response times (~100ms) - suitable for Kubernetes liveness/readiness probes
3. **LLM Inference:** Chat completions averaging ~3 seconds is expected for Mistral-7B model inference
4. **Models Endpoint:** Quick metadata retrieval (~100ms)

## Test Artifacts

- **HTML Report:** `report.html`
- **Statistics CSV:** `test_stats.csv`
- **Stats History:** `test_stats_history.csv`

## Next Steps

1. Run full baseline test (10 users, 5 minutes) for more comprehensive data
2. Run stress test to identify breaking points
3. Validate autoscaling triggers under sustained load (Prompt 17)
