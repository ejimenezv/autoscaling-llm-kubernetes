"""
API Gateway for LLM Service
============================
FastAPI application providing OpenAI-compatible API endpoints
with rate limiting, metrics, and health checks.
"""

import os
import time
from typing import Optional, List
from contextlib import asynccontextmanager

import httpx
from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse
from pydantic import BaseModel
from prometheus_client import Counter, Histogram, generate_latest, CONTENT_TYPE_LATEST
import logging

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Environment variables
VLLM_HOST = os.getenv("VLLM_HOST", "vllm-server")
VLLM_PORT = os.getenv("VLLM_PORT", "8000")
VLLM_URL = f"http://{VLLM_HOST}:{VLLM_PORT}"
MAX_RETRIES = int(os.getenv("MAX_RETRIES", "3"))
TIMEOUT = float(os.getenv("TIMEOUT", "120.0"))

# Prometheus metrics
REQUEST_COUNT = Counter(
    "api_requests_total",
    "Total API requests",
    ["method", "endpoint", "status"]
)
REQUEST_LATENCY = Histogram(
    "api_request_latency_seconds",
    "Request latency in seconds",
    ["method", "endpoint"],
    buckets=[0.1, 0.25, 0.5, 1.0, 2.5, 5.0, 10.0, 30.0, 60.0, 120.0]
)
TOKENS_GENERATED = Counter(
    "tokens_generated_total",
    "Total tokens generated"
)
ACTIVE_REQUESTS = Counter(
    "active_requests",
    "Currently active requests"
)


# Pydantic models
class Message(BaseModel):
    role: str
    content: str


class ChatCompletionRequest(BaseModel):
    model: str
    messages: List[Message]
    max_tokens: Optional[int] = 256
    temperature: Optional[float] = 0.7
    top_p: Optional[float] = 1.0
    stream: Optional[bool] = False
    stop: Optional[List[str]] = None


class CompletionRequest(BaseModel):
    model: str
    prompt: str
    max_tokens: Optional[int] = 256
    temperature: Optional[float] = 0.7
    top_p: Optional[float] = 1.0
    stream: Optional[bool] = False
    stop: Optional[List[str]] = None


class HealthResponse(BaseModel):
    status: str
    vllm_status: str
    timestamp: float


# HTTP client
http_client: Optional[httpx.AsyncClient] = None


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Manage application lifespan."""
    global http_client
    http_client = httpx.AsyncClient(timeout=TIMEOUT)
    logger.info(f"API Gateway started. vLLM backend: {VLLM_URL}")
    yield
    await http_client.aclose()
    logger.info("API Gateway shutdown")


# FastAPI app
app = FastAPI(
    title="LLM API Gateway",
    description="OpenAI-compatible API Gateway for LLM inference",
    version="1.0.0",
    lifespan=lifespan
)

# CORS middleware
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def metrics_middleware(request: Request, call_next):
    """Middleware to track request metrics."""
    start_time = time.time()
    response = await call_next(request)
    duration = time.time() - start_time

    REQUEST_COUNT.labels(
        method=request.method,
        endpoint=request.url.path,
        status=response.status_code
    ).inc()

    REQUEST_LATENCY.labels(
        method=request.method,
        endpoint=request.url.path
    ).observe(duration)

    return response


@app.get("/health", response_model=HealthResponse)
async def health_check():
    """Health check endpoint."""
    vllm_status = "unknown"

    try:
        response = await http_client.get(f"{VLLM_URL}/health", timeout=5.0)
        vllm_status = "healthy" if response.status_code == 200 else "unhealthy"
    except Exception as e:
        logger.warning(f"vLLM health check failed: {e}")
        vllm_status = "unreachable"

    return HealthResponse(
        status="healthy",
        vllm_status=vllm_status,
        timestamp=time.time()
    )


@app.get("/ready")
async def readiness_check():
    """Readiness probe for Kubernetes.

    The API Gateway is considered ready as long as it can accept requests.
    vLLM availability is reported but doesn't block readiness - this allows
    the gateway to serve error responses when vLLM is scaling up.
    """
    vllm_available = False
    try:
        response = await http_client.get(f"{VLLM_URL}/health", timeout=5.0)
        vllm_available = response.status_code == 200
    except httpx.RequestError:
        pass

    return {
        "status": "ready",
        "vllm_available": vllm_available,
        "message": "Gateway ready" if vllm_available else "Gateway ready, vLLM backend unavailable"
    }


@app.get("/metrics")
async def metrics():
    """Prometheus metrics endpoint."""
    return Response(
        content=generate_latest(),
        media_type=CONTENT_TYPE_LATEST
    )


@app.post("/v1/chat/completions")
async def chat_completions(request: ChatCompletionRequest):
    """OpenAI-compatible chat completions endpoint."""
    logger.info(f"Chat completion request: model={request.model}, stream={request.stream}")

    try:
        payload = request.model_dump()

        if request.stream:
            return StreamingResponse(
                stream_chat_response(payload),
                media_type="text/event-stream"
            )

        response = await http_client.post(
            f"{VLLM_URL}/v1/chat/completions",
            json=payload,
            timeout=TIMEOUT
        )

        if response.status_code != 200:
            raise HTTPException(
                status_code=response.status_code,
                detail=response.text
            )

        result = response.json()

        # Track tokens
        if "usage" in result:
            TOKENS_GENERATED.inc(result["usage"].get("completion_tokens", 0))

        return result

    except httpx.RequestError as e:
        logger.error(f"Request to vLLM failed: {e}")
        raise HTTPException(status_code=503, detail="Backend service unavailable")


async def stream_chat_response(payload: dict):
    """Stream chat completion response."""
    async with http_client.stream(
        "POST",
        f"{VLLM_URL}/v1/chat/completions",
        json=payload,
        timeout=TIMEOUT
    ) as response:
        async for chunk in response.aiter_bytes():
            yield chunk


@app.post("/v1/completions")
async def completions(request: CompletionRequest):
    """OpenAI-compatible completions endpoint."""
    logger.info(f"Completion request: model={request.model}, stream={request.stream}")

    try:
        payload = request.model_dump()

        if request.stream:
            return StreamingResponse(
                stream_completion_response(payload),
                media_type="text/event-stream"
            )

        response = await http_client.post(
            f"{VLLM_URL}/v1/completions",
            json=payload,
            timeout=TIMEOUT
        )

        if response.status_code != 200:
            raise HTTPException(
                status_code=response.status_code,
                detail=response.text
            )

        result = response.json()

        # Track tokens
        if "usage" in result:
            TOKENS_GENERATED.inc(result["usage"].get("completion_tokens", 0))

        return result

    except httpx.RequestError as e:
        logger.error(f"Request to vLLM failed: {e}")
        raise HTTPException(status_code=503, detail="Backend service unavailable")


async def stream_completion_response(payload: dict):
    """Stream completion response."""
    async with http_client.stream(
        "POST",
        f"{VLLM_URL}/v1/completions",
        json=payload,
        timeout=TIMEOUT
    ) as response:
        async for chunk in response.aiter_bytes():
            yield chunk


@app.get("/v1/models")
async def list_models():
    """List available models."""
    try:
        response = await http_client.get(f"{VLLM_URL}/v1/models", timeout=10.0)
        if response.status_code == 200:
            return response.json()
        return {"data": [], "object": "list"}
    except httpx.RequestError:
        return {"data": [], "object": "list"}


@app.get("/")
async def root():
    """Root endpoint with API information."""
    return {
        "name": "LLM API Gateway",
        "version": "1.0.0",
        "endpoints": {
            "health": "/health",
            "ready": "/ready",
            "metrics": "/metrics",
            "chat": "/v1/chat/completions",
            "completions": "/v1/completions",
            "models": "/v1/models"
        }
    }


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8080)
