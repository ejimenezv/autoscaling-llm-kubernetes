# Prompt 13: Validate API Functionality

## Context

The LLM application is deployed on EKS. Now we need to validate all functionality.

**Previous Work:** Application deployed (Prompt 12)

## Objectives

1. Test all API endpoints
2. Measure response times
3. Verify streaming responses
4. Document API behavior
5. Create test scripts

## Actions

### Step 1: Create API Test Script

Create `scripts/test-api.sh`:

```bash
#!/bin/bash
# API Test Script

API_URL="${API_URL:-https://llm-api.enjimenez.com}"

echo "Testing LLM API at: $API_URL"
echo "=============================================="

# Health check
echo -e "\n=== Health Check ==="
curl -s "$API_URL/health" | jq .

# Models list
echo -e "\n=== Available Models ==="
curl -s "$API_URL/v1/models" | jq .

# Chat completion
echo -e "\n=== Chat Completion Test ==="
START=$(date +%s.%N)
RESPONSE=$(curl -s -X POST "$API_URL/v1/chat/completions" \
    -H "Content-Type: application/json" \
    -d '{
        "model": "mistralai/Mistral-7B-Instruct-v0.2",
        "messages": [{"role": "user", "content": "Say hello in one sentence."}],
        "max_tokens": 50
    }')
END=$(date +%s.%N)
DURATION=$(echo "$END - $START" | bc)

echo "$RESPONSE" | jq .
echo "Response time: ${DURATION}s"

# Metrics
echo -e "\n=== Metrics Endpoint ==="
curl -s "$API_URL/metrics" | head -20

echo -e "\n=============================================="
echo "API Testing Complete"
```

Make executable:
```bash
chmod +x scripts/test-api.sh
./scripts/test-api.sh
```

### Step 2: Test Streaming Response

```bash
# Test streaming
curl -N -X POST "https://llm-api.enjimenez.com/v1/chat/completions" \
    -H "Content-Type: application/json" \
    -d '{
        "model": "mistralai/Mistral-7B-Instruct-v0.2",
        "messages": [{"role": "user", "content": "Count from 1 to 5."}],
        "max_tokens": 100,
        "stream": true
    }'
```

### Step 3: Measure Latency

```bash
# Run multiple requests and measure latency
for i in {1..5}; do
    echo "Request $i:"
    time curl -s -X POST "https://llm-api.enjimenez.com/v1/chat/completions" \
        -H "Content-Type: application/json" \
        -d '{
            "model": "mistralai/Mistral-7B-Instruct-v0.2",
            "messages": [{"role": "user", "content": "Hi"}],
            "max_tokens": 10
        }' > /dev/null
done
```

### Step 4: Document Results

Update `docs/deployment-log.md`:

```markdown
## Prompt 13: API Validation Results

### Endpoint Tests
| Endpoint | Status | Response Time |
|----------|--------|---------------|
| /health | ✓ | <100ms |
| /v1/models | ✓ | <200ms |
| /v1/chat/completions | ✓ | ~2-5s |
| /metrics | ✓ | <100ms |

### Performance Metrics
- Time to First Token (TTFT): ~500ms
- Tokens per Second: ~30-40
- P50 Latency: XXms
- P90 Latency: XXms
```

---

## Validation Checklist

- [ ] Health endpoint returns healthy
- [ ] Models endpoint lists the model
- [ ] Chat completions work
- [ ] Streaming responses work
- [ ] Metrics endpoint accessible
- [ ] Response times documented

---

## Next Steps

Proceed to **Prompt 14: Setup Monitoring Stack**
