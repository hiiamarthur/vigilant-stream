defmodule Processor.SupervisorEnhanced do
  @moduledoc """
  Enhanced supervisor with fault tolerance, restart strategies, and monitoring.
  """

  use Supervisor
  require Logger

  def start_link(init_arg) do
    Supervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    Logger.info("[SUPERVISOR] Starting enhanced processor with fault tolerance")

    children = [
      # Resilience manager (ETS tables for circuit breaker, rate limiting)
      {Processor.ResilienceManager, []},

      # Enhanced Broadway consumer with back pressure and fault tolerance
      {Processor.ConsumerEnhanced, []},

      # Health checker (monitors system health)
      {Processor.HealthChecker, []},

      # Metrics collector (optional - for production monitoring)
      {Processor.MetricsCollector, []}
    ]

    # Supervisor strategy with fault tolerance
    opts = [
      strategy: :one_for_one,
      max_restarts: 10,        # Allow up to 10 restarts
      max_seconds: 60,         # Within 60 seconds
      name: __MODULE__
    ]

    Supervisor.init(children, opts)
  end

  @doc """
  Get supervisor status and child information
  """
  def status do
    children = Supervisor.which_children(__MODULE__)

    IO.puts("\n🏗️  SUPERVISOR STATUS")
    IO.puts("=" <> String.duplicate("=", 50))

    Enum.each(children, fn {id, pid, type, modules} ->
      status = if is_pid(pid), do: "✅ Running", else: "❌ Not running"
      IO.puts("#{status} #{id} (#{type}) - #{inspect(pid)}")

      # Get additional info for running processes
      if is_pid(pid) do
        info = Process.info(pid, [:message_queue_len, :memory])
        IO.puts("    Queue: #{info[:message_queue_len]} | Memory: #{format_memory(info[:memory])}")
      end
    end)

    # Show resilience metrics
    IO.puts("\n📊 RESILIENCE METRICS")
    IO.puts("=" <> String.duplicate("=", 50))

    try do
      metrics = Processor.ResilienceManager.get_metrics()
      Enum.each(metrics, fn {key, value} ->
        IO.puts("#{key}: #{value}")
      end)
    rescue
      _ -> IO.puts("Resilience manager not available")
    end

    IO.puts("\n🔄 RESTART STATS")
    IO.puts("=" <> String.duplicate("=", 50))
    restart_intensity = Supervisor.count_children(__MODULE__)
    IO.puts("Active children: #{restart_intensity[:active]}")
    IO.puts("Total children: #{restart_intensity[:specs]}")
  end

  defp format_memory(bytes) when bytes < 1024 * 1024, do: "#{div(bytes, 1024)} KB"
  defp format_memory(bytes), do: "#{div(bytes, 1024 * 1024)} MB"
end