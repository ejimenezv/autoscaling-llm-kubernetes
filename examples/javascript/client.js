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
