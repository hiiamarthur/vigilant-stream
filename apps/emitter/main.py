import json
import pika
import socket
import os
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from Model.RiskSignal import RiskSignal

RABBITMQ_HOST = os.getenv("RABBITMQ_HOST", "localhost")
INSTANCE_ID = socket.gethostname()

app = FastAPI(
    title="VigilantStream Emitter",
    description="A high-concurrent producer generating mock IP/Risk telemetry.",
)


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
            properties=pika.BasicProperties(delivery_mode=2),  # Make message persistent
        )
        connection.close()
    except Exception as e:
        raise HTTPException(
            status_code=500, detail=f"Failed to send message to broker: {str(e)}"
        )


@app.get("/health")
def health_check():
    return {
        "status": "healthy",
        "instance": INSTANCE_ID,
        "rabbitmq_host": RABBITMQ_HOST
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
