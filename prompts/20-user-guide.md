# Prompt 20: Create User Guide Documentation

## Context

CI/CD pipeline is created. Now we create user-facing documentation.

**Previous Work:** CI/CD pipeline (Prompt 19)

## Objectives

1. Create comprehensive User Guide
2. Document API endpoints
3. Provide code examples
4. Document error handling

## Actions

### Step 1: Create User Guide

Create `docs/07-user-guide.md`:

```markdown
# LLM API User Guide

## Overview

This API provides OpenAI-compatible endpoints for LLM inference using Mistral 7B.

**Base URL:** `https://llm-api.enjimenez.com`

## Quick Start

### Health Check
```bash
curl https://llm-api.enjimenez.com/health
```

### Chat Completion
```bash
curl -X POST https://llm-api.enjimenez.com/v1/chat/completions \
    -H "Content-Type: application/json" \
    -d '{
        "model": "mistralai/Mistral-7B-Instruct-v0.2",
        "messages": [
            {"role": "user", "content": "Hello!"}
        ],
        "max_tokens": 100
    }'
```

## API Reference

### POST /v1/chat/completions

Chat completion endpoint (OpenAI-compatible).

**Request Body:**
```json
{
    "model": "mistralai/Mistral-7B-Instruct-v0.2",
    "messages": [
        {"role": "system", "content": "You are a helpful assistant."},
        {"role": "user", "content": "Hello!"}
    ],
    "max_tokens": 256,
    "temperature": 0.7,
    "top_p": 1.0,
    "stream": false
}
```

**Response:**
```json
{
    "id": "cmpl-xxx",
    "object": "chat.completion",
    "created": 1234567890,
    "model": "mistralai/Mistral-7B-Instruct-v0.2",
    "choices": [
        {
            "index": 0,
            "message": {
                "role": "assistant",
                "content": "Hello! How can I help you today?"
            },
            "finish_reason": "stop"
        }
    ],
    "usage": {
        "prompt_tokens": 10,
        "completion_tokens": 15,
        "total_tokens": 25
    }
}
```

### GET /v1/models

List available models.

### GET /health

Health check endpoint.

### GET /metrics

Prometheus metrics endpoint.

## Code Examples

### Python
```python
import requests

response = requests.post(
    "https://llm-api.enjimenez.com/v1/chat/completions",
    json={
        "model": "mistralai/Mistral-7B-Instruct-v0.2",
        "messages": [{"role": "user", "content": "Hello!"}],
        "max_tokens": 100
    }
)
print(response.json()["choices"][0]["message"]["content"])
```

### JavaScript
```javascript
const response = await fetch(
    "https://llm-api.enjimenez.com/v1/chat/completions",
    {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
            model: "mistralai/Mistral-7B-Instruct-v0.2",
            messages: [{ role: "user", content: "Hello!" }],
            max_tokens: 100
        })
    }
);
const data = await response.json();
console.log(data.choices[0].message.content);
```

### Streaming
```python
import requests

response = requests.post(
    "https://llm-api.enjimenez.com/v1/chat/completions",
    json={
        "model": "mistralai/Mistral-7B-Instruct-v0.2",
        "messages": [{"role": "user", "content": "Count to 5"}],
        "max_tokens": 100,
        "stream": True
    },
    stream=True
)

for line in response.iter_lines():
    if line:
        print(line.decode())
```

## Best Practices

1. **Use appropriate max_tokens:** Set based on expected response length
2. **Handle timeouts:** Set client timeout to at least 60 seconds
3. **Implement retries:** Use exponential backoff for transient errors
4. **Use streaming:** For long responses, use streaming for better UX

## Error Handling

| Status Code | Meaning | Action |
|-------------|---------|--------|
| 200 | Success | Process response |
| 400 | Bad Request | Check request format |
| 503 | Service Unavailable | Retry with backoff |
| 504 | Gateway Timeout | Retry or reduce max_tokens |

## Rate Limits

- Default: 10 requests/minute per IP
- Burst: Up to 20 requests
- Contact admin for higher limits

## Support

For issues, check:
1. Health endpoint status
2. Your request format
3. Network connectivity
```

### Step 2: Create Example Clients

Create `examples/python/client.py`:

```python
"""
LLM API Python Client Example
"""
import requests
from typing import Optional, List, Dict

class LLMClient:
    def __init__(self, base_url: str = "https://llm-api.enjimenez.com"):
        self.base_url = base_url
        self.session = requests.Session()

    def chat(
        self,
        messages: List[Dict[str, str]],
        max_tokens: int = 256,
        temperature: float = 0.7
    ) -> str:
        response = self.session.post(
            f"{self.base_url}/v1/chat/completions",
            json={
                "model": "mistralai/Mistral-7B-Instruct-v0.2",
                "messages": messages,
                "max_tokens": max_tokens,
                "temperature": temperature
            },
            timeout=60
        )
        response.raise_for_status()
        return response.json()["choices"][0]["message"]["content"]

    def health(self) -> dict:
        response = self.session.get(f"{self.base_url}/health")
        return response.json()

if __name__ == "__main__":
    client = LLMClient()
    print("Health:", client.health())
    response = client.chat([{"role": "user", "content": "Hello!"}])
    print("Response:", response)
```

Create `examples/javascript/client.js`:

```javascript
/**
 * LLM API JavaScript Client Example
 */
class LLMClient {
    constructor(baseUrl = "https://llm-api.enjimenez.com") {
        this.baseUrl = baseUrl;
    }

    async chat(messages, maxTokens = 256, temperature = 0.7) {
        const response = await fetch(`${this.baseUrl}/v1/chat/completions`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
                model: "mistralai/Mistral-7B-Instruct-v0.2",
                messages,
                max_tokens: maxTokens,
                temperature
            })
        });
        const data = await response.json();
        return data.choices[0].message.content;
    }

    async health() {
        const response = await fetch(`${this.baseUrl}/health`);
        return response.json();
    }
}

// Usage
const client = new LLMClient();
client.health().then(console.log);
client.chat([{ role: "user", content: "Hello!" }]).then(console.log);
```

---

## Validation Checklist

- [ ] User Guide created
- [ ] API reference documented
- [ ] Code examples provided
- [ ] Error handling documented

---

## Next Steps

Proceed to **Prompt 21: Create Admin Guide**
