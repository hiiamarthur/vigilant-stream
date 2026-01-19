import json
import pika
import socket
import os
import time
from fastapi import FastAPI, HTTPException, Request
from pydantic import BaseModel
from Model.RiskSignal import RiskSignal
import logging

logging.basicConfig(
    level=logging.INFO, format="%(asctime)s - %(name)s - %(levelname)s - %(message)s"
)
logger = logging.getLogger(__name__)

RABBITMQ_HOST = os.getenv("RABBITMQ_HOST", "localhost")
INSTANCE_ID = socket.gethostname()

app = FastAPI(
    title="VigilantStream Emitter",
    description="A high-concurrent producer generating mock IP/Risk telemetry.",
)


@app.middleware("http")
async def logging_middleware(request: Request, call_next):
    """
    Built-in middleware approach - defined in main.py
    This is the traditional FastAPI way
    """
    start_time = time.time()

    # Log incoming request
    logger.info(f"[{INSTANCE_ID}] Incoming {request.method} request to {request.url.path}")

    # Process the request
    response = await call_next(request)

    # Calculate process time
    process_time = time.time() - start_time

    # Log response
    logger.info(f"[{INSTANCE_ID}] Completed {request.method} {request.url.path} - Status: {response.status_code} - Time: {process_time:.3f}s")

    # Add custom headers
    response.headers["X-Process-Time"] = str(process_time)
    response.headers["X-Instance-ID"] = INSTANCE_ID

    return response


def send_to_broker(message: dict):
    try:
        connection = pika.BlockingConnection(
            pika.ConnectionParameters(host=RABBITMQ_HOST)
        )
        channel = connection.channel()
        # Declare queue to ensure it exists
        channel.queue_declare(queue="risk_signals", durable=True)
        channel.basic_publish(
            exchange="",
            routing_key="risk_signals",
            body=json.dumps(message).encode("utf-8"),
            properties=pika.BasicProperties(
                delivery_mode=2, content_type="application/json"
            ),  # Make message persistent
        )
        connection.close()
    except pika.exceptions.AMQPConnectionError as e:
        logger.error(f"Failed to connect to broker: {str(e)}")
        raise HTTPException(
            status_code=500, detail=f"Failed to connect to broker: {str(e)}"
        )
    except Exception as e:
        logger.error(f"Failed to send message to broker: {str(e)}")
        raise HTTPException(
            status_code=500, detail=f"Failed to send message to broker: {str(e)}"
        )


@app.get("/health")
def health_check():
    return {
        "status": "healthy",
        "instance": INSTANCE_ID,
        "rabbitmq_host": RABBITMQ_HOST,
    }


@app.post("/ingest")
def ingest_risk_signal(signal: RiskSignal):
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
