"""
Example of how to use multiple middleware with FastAPI
This shows different ways to organize and apply middleware
"""

import json
import pika
import socket
import os
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from Model.RiskSignal import RiskSignal
from middleware import (
    setup_logging_middleware,
    setup_auth_middleware,
    setup_rate_limit_middleware
)
import logging

logging.basicConfig(
    level=logging.INFO, format="%(asctime)s - %(name)s - %(levelname)s - %(message)s"
)
logger = logging.getLogger(__name__)

RABBITMQ_HOST = os.getenv("RABBITMQ_HOST", "localhost")
INSTANCE_ID = socket.gethostname()

app = FastAPI(
    title="VigilantStream Emitter with Multiple Middleware",
    description="A high-concurrent producer with authentication and rate limiting.",
)

# Setup middleware in order (last added = first to execute)
# Order matters! They execute in LIFO order (Last In, First Out)

# 1. Logging middleware (executes last, logs everything)
setup_logging_middleware(app)

# 2. Rate limiting middleware (executes second)
setup_rate_limit_middleware(app, max_requests=50, time_window=60)

# 3. Auth middleware (executes first, blocks unauthorized requests early)
# Uncomment to enable authentication:
# setup_auth_middleware(app, api_key="your-secret-api-key")


def send_to_broker(message: dict):
    """Send message to RabbitMQ broker"""
    try:
        connection = pika.BlockingConnection(
            pika.ConnectionParameters(host=RABBITMQ_HOST)
        )
        channel = connection.channel()
        channel.queue_declare(queue="risk_signals", durable=True)
        channel.basic_publish(
            exchange="",
            routing_key="risk_signals",
            body=json.dumps(message).encode("utf-8"),
            properties=pika.BasicProperties(
                delivery_mode=2, content_type="application/json"
            ),
        )
        connection.close()
    except Exception as e:
        logger.error(f"Failed to send message to broker: {str(e)}")
        raise HTTPException(
            status_code=500, detail=f"Failed to send message to broker: {str(e)}"
        )


@app.get("/health")
def health_check():
    """Health check endpoint (bypasses auth and rate limiting)"""
    return {
        "status": "healthy",
        "instance": INSTANCE_ID,
        "rabbitmq_host": RABBITMQ_HOST,
    }


@app.post("/ingest")
def ingest_risk_signal(signal: RiskSignal):
    """
    Ingest risk signal endpoint
    - Requires authentication (if enabled)
    - Subject to rate limiting
    - Fully logged
    """
    try:
        data = signal.model_dump()
        send_to_broker(data)
        return {
            "status": "success",
            "data": data,
            "message": "Risk signal sent to broker",
            "instance": INSTANCE_ID,
        }
    except Exception as e:
        raise HTTPException(
            status_code=500, detail=f"Failed to ingest risk signal: {str(e)}"
        )


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)