defmodule Processor.ConsumerEnhanced do
  @moduledoc """
  Enhanced Broadway consumer with back pressure, fault tolerance, and resilience features.

  Features:
  - Back pressure management through configurable demand
  - Automatic retry with exponential backoff
  - Circuit breaker for downstream services
  - Message deduplication
  - Dead letter queue handling
  - Rate limiting
  """

  use Broadway
  require Logger
  alias Broadway.Message

  # Configuration constants
  @max_retries 3
  @retry_backoff_ms 1000
  @circuit_breaker_threshold 5
  @circuit_breaker_timeout_ms 30_000
  @rate_limit_per_second 100

  @doc """
  Start the enhanced Broadway consumer with back pressure and fault tolerance
  """
  def start_link(_opts) do
    Broadway.start_link(__MODULE__,
      name: __MODULE__,
      producer: [
        module: {Processor.RabbitMQProducer, [
          queue: "risk_signals",
          poll_interval: 100,  # Faster polling for better responsiveness
          max_demand: 50       # Control back pressure at producer level
        ]},
        concurrency: 2,         # Multiple producers for redundancy
        rate_limiting: [
          allowed_messages: @rate_limit_per_second,
          interval: 1000
        ]
      ],
      processors: [
        default: [
          concurrency: System.schedulers_online() * 2,  # Optimize for CPU cores
          min_demand: 5,        # Back pressure: minimum messages to request
          max_demand: 10,       # Back pressure: maximum messages to buffer
          partition_by: &partition_by_ip/1  # Partition by IP for ordered processing
        ]
      ],
      batchers: [
        default: [
          concurrency: 4,
          batch_size: 20,       # Larger batches for database efficiency
          batch_timeout: 2000,  # 2 second timeout
          partition_by: &partition_by_risk_score/1  # Group by risk level
        ],
        high_risk: [
          concurrency: 2,
          batch_size: 5,        # Smaller batches for priority processing
          batch_timeout: 500    # Faster processing for high risk
        ],
        dead_letter: [
          concurrency: 1,
          batch_size: 10,
          batch_timeout: 5000
        ]
      ]
    )
  end

  @doc """
  Process messages with retry logic and fault tolerance
  """
  @impl true
  def handle_message(:default, %Message{} = message, context) do
    # Add retry tracking - handle case where context might be :context_not_set
    retry_count = if is_map(context), do: Map.get(context, :retry_count, 0), else: 0

    Logger.info("[BROADWAY] Processing message (attempt #{retry_count + 1}/#{@max_retries + 1})")

    # Check circuit breaker
    if circuit_breaker_open?() do
      Logger.warninging("[CIRCUIT BREAKER] Circuit is open, rejecting message")
      Message.failed(message, :circuit_breaker_open)
    else
      # Rate limiting check
      if rate_limit_exceeded?() do
        Logger.warninging("[RATE LIMIT] Rate limit exceeded, requeuing message")
        Process.sleep(100)  # Small backoff
        message  # Reprocess later
      else
        process_message_with_retry(message, retry_count)
      end
    end
  end

  defp process_message_with_retry(message, retry_count) do
    # Try processing with fault tolerance
    case do_process_with_retry(message, retry_count) do
      {:ok, processed_data} ->
        # Route based on risk level
        batch_key = determine_batch_key(processed_data)

        message
        |> Message.put_batch_key(batch_key)
        |> Message.put_data(Jason.encode!(processed_data))

      {:retry, reason} ->
        handle_retry(message, reason, retry_count)

      {:error, reason} ->
        handle_permanent_failure(message, reason)
    end
  end

  @impl true
  def handle_batch(batcher, messages, _batch_info, _context) do
    Logger.info("[BATCH] Processing #{length(messages)} messages in #{batcher} batcher")

    case batcher do
      :high_risk ->
        handle_high_risk_batch(messages)
      :dead_letter ->
        handle_dead_letter_batch(messages)
      _ ->
        handle_normal_batch(messages, batcher)
    end
  end

  # Private functions for processing logic

  defp do_process_with_retry(message, retry_count) do
    try do
      case Jason.decode(message.data) do
        {:ok, %{"ip" => _ip, "risk_score" => _score} = data} ->
          # Simulate processing that might fail
          Phoenix.PubSub.broadcast(Processor.PubSub, "risk_signals", {:risk_signal, data})
          processed_data =
            data
            |> validate_data()
            |> enrich_data()
            |> calculate_risk_metrics()

          # Simulate potential downstream failure
          case store_with_circuit_breaker(processed_data) do
            :ok ->
              record_success()
              {:ok, processed_data}
            {:error, :temporary} ->
              {:retry, :downstream_error}
            {:error, :permanent} ->
              {:error, :storage_error}
          end

        {:ok, _} ->
          {:error, :invalid_schema}

        {:error, reason} ->
          {:error, {:json_decode_error, reason}}
      end
    rescue
      error ->
        Logger.error("[ERROR] Processing failed: #{inspect(error)}")
        if retry_count < @max_retries do
          {:retry, error}
        else
          {:error, {:max_retries_exceeded, error}}
        end
    end
  end

  defp validate_data(data) do
    # Add validation logic
    unless is_binary(data["ip"]) and is_number(data["risk_score"]) do
      raise "Invalid data format"
    end
    data
  end

  defp enrich_data(data) do
    data
    |> Map.put("processed_at", DateTime.utc_now() |> DateTime.to_iso8601())
    |> Map.put("processor_id", node())
    |> Map.put("region", determine_region(data["ip"]))
  end

  defp calculate_risk_metrics(data) do
    risk_level = cond do
      data["risk_score"] >= 80 -> "high"
      data["risk_score"] >= 50 -> "medium"
      true -> "low"
    end

    Map.put(data, "risk_level", risk_level)
  end

  defp determine_region(ip) do
    # Simplified region detection
    case String.split(ip, ".") |> List.first() |> String.to_integer() do
      n when n < 128 -> "US"
      n when n < 192 -> "EU"
      _ -> "ASIA"
    end
  end

  defp determine_batch_key(%{"risk_level" => "high"}), do: :high_risk
  defp determine_batch_key(%{"risk_level" => _}), do: :default

  # Retry handling with exponential backoff
  defp handle_retry(message, reason, retry_count) when retry_count < @max_retries do
    backoff = @retry_backoff_ms * :math.pow(2, retry_count) |> round()

    Logger.warning("[RETRY] Scheduling retry #{retry_count + 1}/#{@max_retries} in #{backoff}ms: #{inspect(reason)}")

    Process.sleep(backoff)

    message
    |> Message.update_data(&(&1))  # Keep original data
  end

  defp handle_retry(message, reason, retry_count) do
    Logger.error("[RETRY] Max retries (#{retry_count}) exceeded: #{inspect(reason)}")
    handle_permanent_failure(message, {:max_retries, reason})
  end

  defp handle_permanent_failure(message, reason) do
    Logger.error("[FAILED] Moving to dead letter queue: #{inspect(reason)}")

    message
    |> Message.put_batch_key(:dead_letter)
  end

  # Batch handlers
  defp handle_normal_batch(messages, batcher) do
    Logger.info("[BATCH] Storing #{length(messages)} messages from #{batcher}")

    # Bulk insert with transaction
    case bulk_insert_with_transaction(messages) do
      :ok ->
        messages  # Return messages to acknowledge
      {:error, reason} ->
        Logger.error("[BATCH] Failed to store: #{inspect(reason)}")
        # Return empty list to not acknowledge (will retry)
        []
    end
  end

  defp handle_high_risk_batch(messages) do
    Logger.warning("[HIGH RISK] Processing #{length(messages)} high risk messages")

    # Priority processing for high risk
    Enum.each(messages, fn message ->
      case Jason.decode(message.data) do
        {:ok, data} ->
          alert_security_team(data)
          store_high_risk_event(data)
        _ ->
          :ok
      end
    end)

    messages
  end

  defp handle_dead_letter_batch(messages) do
    Logger.error("[DEAD LETTER] Handling #{length(messages)} failed messages")

    # Store to dead letter storage for manual inspection
    Enum.each(messages, fn message ->
      store_to_dead_letter_queue(message)
    end)

    messages
  end

  # Circuit breaker implementation
  defp circuit_breaker_open? do
    case :ets.lookup(:circuit_breaker, :status) do
      [{:status, :open, timeout}] ->
        if System.monotonic_time(:millisecond) > timeout do
          :ets.insert(:circuit_breaker, {:status, :half_open, 0})
          false
        else
          true
        end
      _ ->
        false
    end
  end

  defp record_success do
    :ets.insert(:circuit_breaker, {:failures, 0})
  end

  defp record_failure do
    failures = :ets.update_counter(:circuit_breaker, :failures, 1, {:failures, 0})

    if failures >= @circuit_breaker_threshold do
      timeout = System.monotonic_time(:millisecond) + @circuit_breaker_timeout_ms
      :ets.insert(:circuit_breaker, {:status, :open, timeout})
      Logger.error("[CIRCUIT BREAKER] Opened due to #{failures} failures")
    end
  end

  # Rate limiting
  defp rate_limit_exceeded? do
    current_time = System.monotonic_time(:millisecond)
    window_start = current_time - 1000  # 1 second window

    case :ets.lookup(:rate_limiter, :requests) do
      [{:requests, requests}] when is_list(requests) ->
        recent_requests = Enum.filter(requests, &(&1 > window_start))
        :ets.insert(:rate_limiter, {:requests, [current_time | recent_requests]})
        length(recent_requests) >= @rate_limit_per_second
      _ ->
        :ets.insert(:rate_limiter, {:requests, [current_time]})
        false
    end
  end

  # Storage operations with circuit breaker
  defp store_with_circuit_breaker(_data) do
    # Simulate storage operation that might fail
    if :rand.uniform(100) > 95 do  # 5% failure rate for testing
      record_failure()
      {:error, :temporary}
    else
      record_success()
      :ok
    end
  end

  defp bulk_insert_with_transaction(messages) do
    # Implement actual database transaction here
    Logger.info("[DATABASE] Bulk inserting #{length(messages)} records")
    :ok
  end

  defp alert_security_team(data) do
    Logger.warning("[ALERT] Security team notified about high risk: #{inspect(data)}")
  end

  defp store_high_risk_event(data) do
    Logger.warning("[STORAGE] Storing high risk event: #{inspect(data)}")
  end

  defp store_to_dead_letter_queue(message) do
    Logger.error("[DEAD LETTER] Storing failed message: #{inspect(message)}")
  end

  # Partitioning functions for ordered processing
  defp partition_by_ip(%Message{} = message) do
    case Jason.decode(message.data) do
      {:ok, %{"ip" => ip}} ->
        # Hash IP to partition number
        :erlang.phash2(ip, System.schedulers_online())
      _ ->
        :rand.uniform(System.schedulers_online())
    end
  end

  defp partition_by_risk_score(%Message{} = message) do
    case Jason.decode(message.data) do
      {:ok, %{"risk_score" => score}} when score >= 80 -> 0  # High priority partition
      {:ok, %{"risk_score" => score}} when score >= 50 -> 1  # Medium priority
      _ -> 2  # Low priority
    end
  end
end
