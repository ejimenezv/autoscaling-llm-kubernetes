# Prompt 16: Create Load Testing Suite

## Context

Monitoring and alerting are configured. Now we create load tests to validate autoscaling.

**Previous Work:** Alerting configured (Prompt 15)

## Objectives

1. Create Locust load testing script
2. Run baseline load tests
3. Document load test results
4. Prepare for autoscaling validation

## Actions

### Step 1: Create Locust Test File

Create `load-tests/locust/locustfile.py`:

```python
"""
Load Testing Script for LLM API
================================
Simulates user traffic to test autoscaling behavior.
"""

import json
import random
from locust import HttpUser, task, between

# Sample prompts for testing
PROMPTS = [
    "What is machine learning?",
    "Explain Kubernetes in simple terms.",
    "Write a haiku about clouds.",
    "What are the benefits of containerization?",
    "How does GPU acceleration work?",
]

class LLMUser(HttpUser):
    """Simulates a user making LLM API requests."""

    wait_time = between(1, 3)  # Wait 1-3 seconds between requests

    @task(10)
    def chat_completion(self):
        """Test chat completion endpoint."""
        payload = {
            "model": "mistralai/Mistral-7B-Instruct-v0.2",
            "messages": [
                {"role": "user", "content": random.choice(PROMPTS)}
            ],
            "max_tokens": 100,
            "temperature": 0.7
        }

        with self.client.post(
            "/v1/chat/completions",
            json=payload,
            headers={"Content-Type": "application/json"},
            catch_response=True
        ) as response:
            if response.status_code == 200:
                response.success()
            else:
                response.failure(f"Status: {response.status_code}")

    @task(3)
    def health_check(self):
        """Test health endpoint."""
        self.client.get("/health")

    @task(1)
    def list_models(self):
        """Test models endpoint."""
        self.client.get("/v1/models")

    def on_start(self):
        """Called when a user starts."""
        # Verify API is accessible
        response = self.client.get("/health")
        if response.status_code != 200:
            print(f"Warning: Health check failed with {response.status_code}")
```

### Step 2: Create Locust Requirements

Create `load-tests/locust/requirements.txt`:

```
locust>=2.20.0
```

### Step 3: Create Load Test Runner Script

Create `load-tests/run-load-test.sh`:

```bash
#!/bin/bash
# Load Test Runner

API_URL="${API_URL:-https://llm-api.enjimenez.com}"
USERS="${USERS:-10}"
SPAWN_RATE="${SPAWN_RATE:-2}"
DURATION="${DURATION:-5m}"
OUTPUT_DIR="load-tests/results/$(date +%Y%m%d_%H%M%S)"

mkdir -p "$OUTPUT_DIR"

echo "=============================================="
echo "LLM API Load Test"
echo "=============================================="
echo "API URL: $API_URL"
echo "Users: $USERS"
echo "Spawn Rate: $SPAWN_RATE"
echo "Duration: $DURATION"
echo "Output: $OUTPUT_DIR"
echo ""

cd load-tests/locust

# Install dependencies
pip install -r requirements.txt -q

# Run Locust
locust -f locustfile.py \
    --host "$API_URL" \
    --users "$USERS" \
    --spawn-rate "$SPAWN_RATE" \
    --run-time "$DURATION" \
    --headless \
    --csv="../results/$(basename $OUTPUT_DIR)/test" \
    --html="../results/$(basename $OUTPUT_DIR)/report.html"

echo ""
echo "Results saved to: $OUTPUT_DIR"
echo "View report: $OUTPUT_DIR/report.html"
```

Make executable:
```bash
chmod +x load-tests/run-load-test.sh
```

### Step 4: Run Baseline Load Test

```bash
# Run 5-minute test with 10 users
USERS=10 SPAWN_RATE=2 DURATION=5m ./load-tests/run-load-test.sh
```

### Step 5: Document Results

Create `load-tests/results/baseline-analysis.md`:

```markdown
# Baseline Load Test Results

## Test Configuration
- Users: 10
- Spawn Rate: 2/s
- Duration: 5 minutes
- Date: [TIMESTAMP]

## Results Summary

### Throughput
- Total Requests: XXX
- Requests/s: X.X
- Failures: X (X%)

### Latency (chat/completions)
| Metric | Value |
|--------|-------|
| Min | XXms |
| P50 | XXms |
| P90 | XXms |
| P99 | XXms |
| Max | XXms |

### Resource Utilization
- GPU Utilization: XX%
- CPU Usage: XX%
- Memory Usage: XX%

## Observations
[Notes about system behavior]
```

---

## Validation Checklist

- [ ] Locust script created
- [ ] Load test runs successfully
- [ ] Results captured to CSV/HTML
- [ ] Baseline metrics documented

---

## Next Steps

Proceed to **Prompt 17: Validate Autoscaling Behavior**
