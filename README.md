# VigilantStream 🛡️

VigilantStream is a distributed, fault-tolerant risk ingestion engine designed to process high-velocity security signals with guaranteed at-least-once delivery. It demonstrates the seamless integration of **Python's** rapid prototyping with **Elixir's** world-class concurrency and fault tolerance.



## 🏗️ System Architecture

The project is architected as a decoupled microservice system to demonstrate horizontal scalability and back-pressure management:

* **Ingestion Layer (Python/FastAPI):** A high-concurrency producer. Requests are distributed via an **Nginx Load Balancer** to multiple FastAPI workers. Includes custom middleware for request timing and client observability.
* **Messaging Tier (RabbitMQ):** Acts as the system's "Shock Absorber." Configured with **durable queues** and **persistent messaging** to ensure zero data loss during consumer downtime.
* **Processing Engine (Elixir/OTP):** A high-throughput consumer built on **Broadway (GenStage)**. It implements demand-driven processing to protect downstream resources from traffic spikes.
* **Real-time Observability (Phoenix LiveView):** A push-based dashboard using **Phoenix PubSub** to stream processed risk signals to the browser via WebSockets instantly.

## 🛠️ Senior-Level Engineering Features

### 1. Adaptive Back-Pressure
Unlike traditional push-based systems, VigilantStream uses Elixir’s **GenStage** (via Broadway). The processor only pulls messages from RabbitMQ when it has the available CPU capacity, preventing memory exhaustion and database connection bottlenecks.

### 2. Fault Tolerance & Self-Healing
The Elixir layer is managed by a **Supervision Tree**. If a processing worker crashes or the DB connection flickers, the supervisor automatically restarts the process state. 
* **Acknowledgment (ACK) Pattern:** Broadway only acknowledges a message once it clears the pipeline. If a process dies mid-task, RabbitMQ automatically requeues the signal for redelivery.

### 3. Observability & Middleware
The Python Emitters utilize custom middleware to inject `X-Process-Time` headers and log `X-Forwarded-For` metadata from the Load Balancer, providing a clear audit trail of signal lineage.

## 🧪 Tech Stack Justification

| Technology | Role | Why? |
| :--- | :--- | :--- |
| **Elixir/OTP** | Logic & Orchestration | Superior concurrency via the BEAM; native support for distributed fault tolerance. |
| **Python** | Signal Generation | High developer velocity and robust libraries for security telemetry simulation. |
| **RabbitMQ** | Message Broker | Industry-standard for reliable asynchronous communication and flow control. |
| **Phoenix** | Observability | LiveView allows for real-time monitoring without the overhead of a heavy JS framework. |

## 🚀 Getting Started

### 1. Spin up Infrastructure
Launch the Load Balancer, RabbitMQ, and 3 instances of the Python Emitter:
```bash
cd infra
docker-compose up -d --build --scale emitter=3 # for static emitter
python3 quick-scale.py scale 4 # for dynamic no of emitter
```
### 2. Start the Elixir Processor
Ensure dependencies are installed and start the Phoenix server:
```bash
cd apps/processor
mix deps.get
iex -S mix phx.server
```

### 3. Stress Test
Run the concurrent Python script to fire 1,000 risk signals at the Load Balancer:

```Bash
python3 stressTest.py
```