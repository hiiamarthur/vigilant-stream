defmodule Processor.HealthChecker do
  @moduledoc """
  Health monitoring service that checks system health and can trigger recovery actions.
  """

  use GenServer
  require Logger

  @check_interval_ms 30_000  # Check every 30 seconds
  @unhealthy_threshold 3     # Mark unhealthy after 3 consecutive failures

  defstruct [
    :timer_ref,
    consecutive_failures: 0,
    last_check: nil,
    status: :healthy
  ]

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    # Schedule first health check
    timer_ref = Process.send_after(self(), :health_check, @check_interval_ms)

    state = %__MODULE__{
      timer_ref: timer_ref,
      last_check: DateTime.utc_now(),
      status: :healthy
    }

    Logger.info("[HEALTH] Health checker started")

    {:ok, state}
  end

  @impl true
  def handle_info(:health_check, state) do
    # Cancel previous timer
    if state.timer_ref do
      Process.cancel_timer(state.timer_ref)
    end

    # Perform health checks
    {_new_status, new_failures} = perform_health_checks(state.consecutive_failures)

    # Determine overall health
    health_status = if new_failures >= @unhealthy_threshold, do: :unhealthy, else: :healthy

    # Take action if status changed
    if health_status != state.status do
      handle_status_change(state.status, health_status)
    end

    # Schedule next check
    timer_ref = Process.send_after(self(), :health_check, @check_interval_ms)

    new_state = %{state |
      timer_ref: timer_ref,
      consecutive_failures: new_failures,
      last_check: DateTime.utc_now(),
      status: health_status
    }

    {:noreply, new_state}
  end

  @impl true
  def handle_call(:get_status, _from, state) do
    status = %{
      status: state.status,
      consecutive_failures: state.consecutive_failures,
      last_check: state.last_check
    }
    {:reply, status, state}
  end

  def get_status do
    GenServer.call(__MODULE__, :get_status)
  end

  # Health check implementations
  defp perform_health_checks(current_failures) do
    checks = [
      check_broadway_consumer(),
      check_rabbitmq_connectivity(),
      check_ets_tables(),
      check_memory_usage(),
      check_message_processing_rate()
    ]

    failed_checks = Enum.count(checks, &(&1 == :failed))

    if failed_checks > 0 do
      Logger.warning("[HEALTH] #{failed_checks} health checks failed")
      {failed_checks, current_failures + 1}
    else
      Logger.debug("[HEALTH] All health checks passed")
      {:healthy, 0}
    end
  end

  defp check_broadway_consumer do
    case Process.whereis(Processor.ConsumerEnhanced) do
      nil ->
        Logger.error("[HEALTH] Broadway consumer not running")
        :failed
      pid when is_pid(pid) ->
        # Check if process is responsive
        case Process.info(pid, [:message_queue_len]) do
          nil ->
            :failed
          info ->
            # Check if message queue is not backed up
            if info[:message_queue_len] > 1000 do
              Logger.warning("[HEALTH] Broadway consumer queue backed up: #{info[:message_queue_len]}")
              :failed
            else
              :passed
            end
        end
    end
  end

  defp check_rabbitmq_connectivity do
    # Check if we can reach RabbitMQ HTTP API
    try do
      url = "http://localhost:15672/api/overview"
      headers = [{"Authorization", "Basic " <> Base.encode64("guest:guest")}]

      case HTTPoison.get(url, headers, [timeout: 5000, recv_timeout: 5000]) do
        {:ok, %HTTPoison.Response{status_code: 200}} ->
          :passed
        {:ok, %HTTPoison.Response{status_code: code}} ->
          Logger.warning("[HEALTH] RabbitMQ API returned status #{code}")
          :failed
        {:error, reason} ->
          Logger.error("[HEALTH] Failed to connect to RabbitMQ: #{inspect(reason)}")
          :failed
      end
    rescue
      error ->
        Logger.error("[HEALTH] RabbitMQ connectivity check failed: #{inspect(error)}")
        :failed
    end
  end

  defp check_ets_tables do
    tables = [:circuit_breaker, :rate_limiter, :metrics]

    missing_tables = Enum.filter(tables, fn table ->
      try do
        :ets.info(table) == :undefined
      rescue
        _ -> true
      end
    end)

    if Enum.empty?(missing_tables) do
      :passed
    else
      Logger.error("[HEALTH] Missing ETS tables: #{inspect(missing_tables)}")
      :failed
    end
  end

  defp check_memory_usage do
    memory = :erlang.memory()
    total_mb = div(memory[:total], 1024 * 1024)
    process_mb = div(memory[:processes], 1024 * 1024)

    # Alert if using more than 1GB total or 500MB for processes
    cond do
      total_mb > 1024 ->
        Logger.warning("[HEALTH] High total memory usage: #{total_mb}MB")
        :failed
      process_mb > 512 ->
        Logger.warning("[HEALTH] High process memory usage: #{process_mb}MB")
        :failed
      true ->
        :passed
    end
  end

  defp check_message_processing_rate do
    try do
      metrics = Processor.ResilienceManager.get_metrics()
      processed = Keyword.get(metrics, :messages_processed, 0)
      failed = Keyword.get(metrics, :messages_failed, 0)

      # Check if failure rate is too high (>10%)
      total = processed + failed
      if total > 100 do
        failure_rate = failed / total
        if failure_rate > 0.1 do
          Logger.warning("[HEALTH] High message failure rate: #{Float.round(failure_rate * 100, 1)}%")
          :failed
        else
          :passed
        end
      else
        :passed
      end
    rescue
      _ ->
        Logger.warning("[HEALTH] Could not check message processing rate")
        :passed  # Don't fail if we can't get metrics
    end
  end

  defp handle_status_change(old_status, new_status) do
    Logger.warning("[HEALTH] Status changed: #{old_status} -> #{new_status}")

    case new_status do
      :unhealthy ->
        trigger_recovery_actions()
      :healthy ->
        Logger.info("[HEALTH] System recovered to healthy state")
        notify_recovery()
    end
  end

  defp trigger_recovery_actions do
    Logger.error("[HEALTH] System unhealthy - triggering recovery actions")

    # Recovery action 1: Reset circuit breaker
    try do
      :ets.insert(:circuit_breaker, {:status, :closed, 0})
      :ets.insert(:circuit_breaker, {:failures, 0})
      Logger.info("[RECOVERY] Reset circuit breaker")
    rescue
      error -> Logger.error("[RECOVERY] Failed to reset circuit breaker: #{inspect(error)}")
    end

    # Recovery action 2: Clear rate limiter
    try do
      :ets.insert(:rate_limiter, {:requests, []})
      Logger.info("[RECOVERY] Cleared rate limiter")
    rescue
      error -> Logger.error("[RECOVERY] Failed to clear rate limiter: #{inspect(error)}")
    end

    # Recovery action 3: Force garbage collection
    :erlang.garbage_collect()
    Logger.info("[RECOVERY] Triggered garbage collection")

    # Recovery action 4: Log current system state
    log_system_state()
  end

  defp notify_recovery do
    # In production, you might send alerts to monitoring systems
    Logger.info("[RECOVERY] System has recovered from unhealthy state")
  end

  defp log_system_state do
    memory = :erlang.memory()
    process_count = :erlang.system_info(:process_count)

    Logger.info("[STATE] Memory: #{inspect(memory)}")
    Logger.info("[STATE] Process count: #{process_count}")

    try do
      metrics = Processor.ResilienceManager.get_metrics()
      Logger.info("[STATE] Metrics: #{inspect(metrics)}")
    rescue
      _ -> Logger.info("[STATE] Could not get metrics")
    end
  end
end
