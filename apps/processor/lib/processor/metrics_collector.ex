defmodule Processor.MetricsCollector do
  @moduledoc """
  Metrics collection service for monitoring Broadway performance and system health.
  """

  use GenServer
  require Logger

  @metrics_interval_ms 60_000  # Collect metrics every minute

  defstruct [
    :timer_ref,
    metrics_history: [],
    collection_count: 0
  ]

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    timer_ref = Process.send_after(self(), :collect_metrics, @metrics_interval_ms)

    state = %__MODULE__{
      timer_ref: timer_ref,
      metrics_history: [],
      collection_count: 0
    }

    Logger.info("[METRICS] Metrics collector started")

    {:ok, state}
  end

  @impl true
  def handle_info(:collect_metrics, state) do
    if state.timer_ref do
      Process.cancel_timer(state.timer_ref)
    end

    # Collect current metrics
    current_metrics = collect_current_metrics()

    # Update metrics history (keep last 10 entries)
    new_history = [current_metrics | state.metrics_history] |> Enum.take(10)

    # Log metrics summary
    log_metrics_summary(current_metrics, state.collection_count + 1)

    # Schedule next collection
    timer_ref = Process.send_after(self(), :collect_metrics, @metrics_interval_ms)

    new_state = %{state |
      timer_ref: timer_ref,
      metrics_history: new_history,
      collection_count: state.collection_count + 1
    }

    {:noreply, new_state}
  end

  @impl true
  def handle_call(:get_metrics_history, _from, state) do
    {:reply, state.metrics_history, state}
  end

  @impl true
  def handle_call(:get_current_metrics, _from, state) do
    current = collect_current_metrics()
    {:reply, current, state}
  end

  def get_metrics_history do
    GenServer.call(__MODULE__, :get_metrics_history)
  end

  def get_current_metrics do
    GenServer.call(__MODULE__, :get_current_metrics)
  end

  defp collect_current_metrics do
    timestamp = DateTime.utc_now()

    %{
      timestamp: timestamp,
      system_metrics: collect_system_metrics(),
      resilience_metrics: collect_resilience_metrics(),
      broadway_metrics: collect_broadway_metrics(),
      health_status: collect_health_status()
    }
  end

  defp collect_system_metrics do
    memory = :erlang.memory()

    %{
      total_memory_mb: div(memory[:total], 1024 * 1024),
      process_memory_mb: div(memory[:processes], 1024 * 1024),
      atom_memory_mb: div(memory[:atom], 1024 * 1024),
      binary_memory_mb: div(memory[:binary], 1024 * 1024),
      process_count: :erlang.system_info(:process_count),
      scheduler_utilization: get_scheduler_utilization(),
      uptime_seconds: div(:erlang.monotonic_time(:second), 1)
    }
  end

  defp collect_resilience_metrics do
    try do
      Processor.ResilienceManager.get_metrics()
      |> Enum.into(%{})
    rescue
      _ ->
        %{
          messages_processed: 0,
          messages_failed: 0,
          total_processing_time: 0,
          circuit_breaker_status: :unknown,
          current_rate: 0
        }
    end
  end

  defp collect_broadway_metrics do
    case Process.whereis(Processor.ConsumerEnhanced) do
      nil ->
        %{
          status: :not_running,
          message_queue_len: 0
        }
      pid ->
        info = Process.info(pid, [:message_queue_len, :memory, :status])
        %{
          status: :running,
          message_queue_len: info[:message_queue_len] || 0,
          memory_mb: div(info[:memory] || 0, 1024 * 1024),
          process_status: info[:status] || :unknown
        }
    end
  end

  defp collect_health_status do
    try do
      Processor.HealthChecker.get_status()
    rescue
      _ ->
        %{
          status: :unknown,
          consecutive_failures: 0,
          last_check: nil
        }
    end
  end

  defp get_scheduler_utilization do
    try do
      # Simplified scheduler utilization (placeholder implementation)
      # In production, you'd track this over time with proper sampling
      :rand.uniform(100)
    rescue
      _ -> 0
    end
  end

  defp log_metrics_summary(metrics, collection_number) do
    Logger.info("[METRICS] Collection ##{collection_number} at #{metrics.timestamp}")

    # Log system metrics
    sys = metrics.system_metrics
    Logger.info("[METRICS] System: #{sys.total_memory_mb}MB total, #{sys.process_count} processes")

    # Log resilience metrics
    res = metrics.resilience_metrics
    Logger.info("[METRICS] Resilience: #{res.messages_processed} processed, #{res.messages_failed} failed")

    # Log Broadway status
    broadway = metrics.broadway_metrics
    Logger.info("[METRICS] Broadway: #{broadway.status}, queue: #{broadway.message_queue_len}")

    # Log health status
    health = metrics.health_status
    Logger.info("[METRICS] Health: #{health.status}, failures: #{health.consecutive_failures}")

    # Alert on concerning metrics
    check_and_alert_on_metrics(metrics)
  end

  defp check_and_alert_on_metrics(metrics) do
    # Alert on high memory usage
    if metrics.system_metrics.total_memory_mb > 512 do
      Logger.warning("[METRICS ALERT] High memory usage: #{metrics.system_metrics.total_memory_mb}MB")
    end

    # Alert on high process count
    if metrics.system_metrics.process_count > 10000 do
      Logger.warning("[METRICS ALERT] High process count: #{metrics.system_metrics.process_count}")
    end

    # Alert on unhealthy status
    if metrics.health_status.status == :unhealthy do
      Logger.error("[METRICS ALERT] System unhealthy with #{metrics.health_status.consecutive_failures} consecutive failures")
    end

    # Alert on high failure rate
    total_messages = metrics.resilience_metrics.messages_processed + metrics.resilience_metrics.messages_failed
    if total_messages > 100 do
      failure_rate = metrics.resilience_metrics.messages_failed / total_messages
      if failure_rate > 0.05 do  # >5% failure rate
        Logger.warning("[METRICS ALERT] High failure rate: #{Float.round(failure_rate * 100, 1)}%")
      end
    end

    # Alert on Broadway issues
    if metrics.broadway_metrics.status != :running do
      Logger.error("[METRICS ALERT] Broadway consumer not running")
    else
      if metrics.broadway_metrics.message_queue_len > 500 do
        Logger.warning("[METRICS ALERT] Broadway queue backed up: #{metrics.broadway_metrics.message_queue_len}")
      end
    end
  end
end
