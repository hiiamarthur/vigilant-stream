defmodule Processor.SimpleConsumer do
  @moduledoc """
  Simple RabbitMQ consumer without Broadway dependencies

  Use this as a reference while Broadway compilation issues are resolved.
  This approach has fewer dependencies and should compile successfully.
  """

  use GenServer
  require Logger

  @doc """
  Start the simple consumer
  """
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Initialize the consumer
  """
  @impl true
  def init(_opts) do
    # Note: This would use :amqp when dependencies are fixed
    # For now, this shows the structure

    state = %{
      connection: nil,
      channel: nil,
      queue: "risk_signals"
    }

    # Schedule connection attempt
    send(self(), :connect)

    {:ok, state}
  end

  @doc """
  Handle GenServer messages:
  - `:connect` - Connect to RabbitMQ
  - `{:basic_deliver, payload, meta}` - Handle incoming RabbitMQ messages
  """
  @impl true
  def handle_info(:connect, state) do
    Logger.info("Attempting to connect to RabbitMQ...")

    # When dependencies are fixed, this would be:
    # {:ok, connection} = AMQP.Connection.open("amqp://guest:guest@localhost:5672")
    # {:ok, channel} = AMQP.Channel.open(connection)
    # AMQP.Queue.declare(channel, state.queue, durable: true)
    # AMQP.Basic.consume(channel, state.queue)

    # For now, just simulate the structure
    updated_state = %{state | connection: :mock, channel: :mock}

    {:noreply, updated_state}
  end

  def handle_info({:basic_deliver, payload, %{delivery_tag: _tag}}, state) do
    Logger.info("Received message: #{payload}")

    case Jason.decode(payload) do
      {:ok, %{"ip" => _ip, "risk_score" => _score} = data} ->
        process_risk_signal(data)
        # AMQP.Basic.ack(state.channel, tag)

      {:error, reason} ->
        Logger.error("Failed to decode message: #{inspect(reason)}")
        # AMQP.Basic.nack(state.channel, tag, requeue: false)
    end

    {:noreply, state}
  end

  defp process_risk_signal(%{"ip" => ip, "risk_score" => score} = data) do
    Logger.info("Processing risk signal: IP=#{ip}, Score=#{score}")

    # Add your processing logic here
    processed_data = Map.merge(data, %{
      "processed_at" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "status" => "processed"
    })

    # Store or forward the processed data
    store_processed_data(processed_data)
  end

  defp store_processed_data(data) do
    # Implement your storage logic here
    Logger.info("Storing processed data: #{inspect(data)}")
    :ok
  end
end
