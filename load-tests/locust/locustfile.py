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
