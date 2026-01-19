defmodule Processor.RabbitMQProducer do
  @moduledoc """
  Custom RabbitMQ producer for Broadway that works around compilation issues.
  This polls RabbitMQ directly using basic HTTP API calls to get messages.
  """

  use GenStage
  require Logger

  @default_queue "risk_signals"
  @rabbitmq_api_url "http://localhost:15672/api"
  @auth_header {"Authorization", "Basic " <> Base.encode64("guest:guest")}

  defstruct [:queue, :poll_interval, :demand, :timer_ref]

  def start_link(opts) do
    GenStage.start_link(__MODULE__, opts)
  end

  @impl true
  def init(opts) do
    queue = Keyword.get(opts, :queue, @default_queue)
    poll_interval = Keyword.get(opts, :poll_interval, 1000)

    state = %__MODULE__{
      queue: queue,
      poll_interval: poll_interval,
      demand: 0,
      timer_ref: nil
    }

    Logger.info("Starting RabbitMQ producer for queue: #{queue}")

    # Start polling for messages
    {:producer, state, demand: :forward}
  end

  @impl true
  def handle_demand(incoming_demand, state) do
    new_demand = state.demand + incoming_demand
    Logger.debug("Received demand: #{incoming_demand}, total demand: #{new_demand}")

    # Start timer if we have demand and no timer running
    new_state =
      if new_demand > 0 and is_nil(state.timer_ref) do
        timer_ref = schedule_poll(state.poll_interval)
        %{state | timer_ref: timer_ref}
      else
        state
      end

    {:noreply, [], %{new_state | demand: new_demand}}
  end

  @impl true
  def handle_info(:poll_messages, state) do
    # Cancel the current timer
    if state.timer_ref do
      Process.cancel_timer(state.timer_ref)
    end

    # Fetch messages if we have demand
    {messages, new_state} =
      if state.demand > 0 do
        fetch_messages(state)
      else
        {[], state}
      end

    # Schedule next poll if we still have demand
    timer_ref =
      if new_state.demand > 0 do
        schedule_poll(state.poll_interval)
      else
        nil
      end

    final_state = %{new_state | timer_ref: timer_ref}

    {:noreply, messages, final_state}
  end

  @impl true
  def handle_info(msg, state) do
    Logger.debug("Unexpected message: #{inspect(msg)}")
    {:noreply, [], state}
  end

  # Helper function to schedule polling
  defp schedule_poll(interval) do
    Process.send_after(self(), :poll_messages, interval)
  end

  # Fetch messages from RabbitMQ using HTTP API
  defp fetch_messages(state) do
    try do
      case get_messages_from_queue(state.queue, min(state.demand, 10)) do
        {:ok, messages} when length(messages) > 0 ->
          broadway_messages = Enum.map(messages, &create_broadway_message/1)
          new_demand = state.demand - length(messages)

          Logger.info("Fetched #{length(messages)} messages from RabbitMQ queue #{state.queue}")

          {broadway_messages, %{state | demand: new_demand}}

        {:ok, []} ->
          Logger.debug("No messages available in queue #{state.queue}")
          {[], state}

        {:error, reason} ->
          Logger.error("Failed to fetch messages from RabbitMQ: #{inspect(reason)}")
          {[], state}
      end
    rescue
      error ->
        Logger.error("Exception while fetching messages: #{inspect(error)}")
        {[], state}
    end
  end

  # Get messages using RabbitMQ HTTP API
  defp get_messages_from_queue(queue, count) do
    url = "#{@rabbitmq_api_url}/queues/%2F/#{queue}/get"

    body = Jason.encode!(%{
      count: count,
      ackmode: "ack_requeue_false",
      encoding: "auto",
      truncate: 50000
    })

    headers = [
      @auth_header,
      {"Content-Type", "application/json"}
    ]

    case HTTPoison.post(url, body, headers) do
      {:ok, %HTTPoison.Response{status_code: 200, body: response_body}} ->
        case Jason.decode(response_body) do
          {:ok, messages} ->
            {:ok, messages}
          {:error, reason} ->
            {:error, "JSON decode error: #{inspect(reason)}"}
        end

      {:ok, %HTTPoison.Response{status_code: status_code}} ->
        {:error, "HTTP error: #{status_code}"}

      {:error, reason} ->
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  # Create Broadway message from RabbitMQ message
  defp create_broadway_message(rabbitmq_message) do
    payload = rabbitmq_message["payload"]

    %Broadway.Message{
      data: payload,
      acknowledger: Broadway.NoopAcknowledger.init()
    }
  end
end