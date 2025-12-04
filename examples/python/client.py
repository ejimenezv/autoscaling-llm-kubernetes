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
