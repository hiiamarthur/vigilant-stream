defmodule Processor.ResilienceManager do
  @moduledoc """
  Manages ETS tables for circuit breaker, rate limiting, and other resilience features.
  """

  use GenServer
  require Logger

  @table_names [:circuit_breaker, :rate_limiter, :metrics]

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    # Create ETS tables for resilience features
    Enum.each(@table_names, fn table_name ->
      :ets.new(table_name, [:named_table, :public, :set])
      Logger.info("[RESILIENCE] Created ETS table: #{table_name}")
    end)

    # Initialize circuit breaker state
    :ets.insert(:circuit_breaker, {:status, :closed, 0})
    :ets.insert(:circuit_breaker, {:failures, 0})

    # Initialize rate limiter
    :ets.insert(:rate_limiter, {:requests, []})

    # Initialize metrics
    :ets.insert(:metrics, {:messages_processed, 0})
    :ets.insert(:metrics, {:messages_failed, 0})
    :ets.insert(:metrics, {:total_processing_time, 0})

    {:ok, %{tables: @table_names}}
  end

  @impl true
  def handle_info({:DOWN, _ref, :process, _pid, _reason}, state) do
    Logger.warning("[RESILIENCE] Process died, but continuing...")
    {:noreply, state}
  end

  def get_metrics do
    [
      messages_processed: get_counter(:messages_processed),
      messages_failed: get_counter(:messages_failed),
      total_processing_time: get_counter(:total_processing_time),
      circuit_breaker_status: get_circuit_breaker_status(),
      current_rate: get_current_rate()
    ]
  end

  def increment_counter(metric) do
    :ets.update_counter(:metrics, metric, 1, {metric, 0})
  end

  def add_processing_time(time_ms) do
    :ets.update_counter(:metrics, :total_processing_time, time_ms, {:total_processing_time, 0})
  end

  defp get_counter(metric) do
    case :ets.lookup(:metrics, metric) do
      [{^metric, count}] -> count
      [] -> 0
    end
  end

  defp get_circuit_breaker_status do
    case :ets.lookup(:circuit_breaker, :status) do
      [{:status, status, _}] -> status
      [] -> :unknown
    end
  end

  defp get_current_rate do
    case :ets.lookup(:rate_limiter, :requests) do
      [{:requests, requests}] ->
        current_time = System.monotonic_time(:millisecond)
        recent = Enum.count(requests, &(&1 > current_time - 1000))
        recent
      [] ->
        0
    end
  end
end
