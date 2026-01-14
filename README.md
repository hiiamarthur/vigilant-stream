# VigilantStream

A distibuted, risk ingestion mock engine designed toprocess high-velocity securit signals.

## Infrastructure
- **Emitter (fastAPI):** A high-concurrent producer generating mock IP/Risk telemetry.
- **Broker (RabbitMQ):** Handle back-pressure and ensures zero data loss.
- **Processor (Elixir):** A consumer utilizing GenStage for demand-driven processing and PostgreSQL for persistnce.

## Why this tech Stack?
- **Elixir:** Chosen for its "Let it Crash" philosophy and superopr handling of concurrent I/O.
- **Python:** Used for it rich ecosystem in data generation and rapid API prototyping.
