defmodule Processor.MetricsCollectorTest do
  use ExUnit.Case, async: false

  alias Processor.MetricsCollector

  setup do
    # Start metrics collector if not already started
    if Process.whereis(MetricsCollector) == nil do
      start_supervised!(MetricsCollector)
    end
    :ok
  end

  describe "MetricsCollector" do
    test "can get current metrics" do
      metrics = MetricsCollector.get_current_metrics()
      
      assert is_map(metrics)
      assert Map.has_key?(metrics, :timestamp)
      assert Map.has_key?(metrics, :system_metrics)
      assert Map.has_key?(metrics, :resilience_metrics)
      assert Map.has_key?(metrics, :broadway_metrics)
      assert Map.has_key?(metrics, :health_status)
    end

    test "can get metrics history" do
      history = MetricsCollector.get_metrics_history()
      
      assert is_list(history)
      # History might be empty initially
    end

    test "current metrics have correct structure" do
      metrics = MetricsCollector.get_current_metrics()
      
      # Check system_metrics structure
      assert is_map(metrics.system_metrics)
      assert Map.has_key?(metrics.system_metrics, :total_memory_mb)
      assert Map.has_key?(metrics.system_metrics, :process_count)
      
      # Check resilience_metrics structure
      assert is_map(metrics.resilience_metrics)
      
      # Check broadway_metrics structure
      assert is_map(metrics.broadway_metrics)
      assert Map.has_key?(metrics.broadway_metrics, :status)
      
      # Check health_status structure
      assert is_map(metrics.health_status)
    end

    test "metrics are collected over time" do
      metrics1 = MetricsCollector.get_current_metrics()
      
      Process.sleep(100)
      metrics2 = MetricsCollector.get_current_metrics()
      
      # Both should be valid metrics
      assert is_map(metrics1)
      assert is_map(metrics2)
      assert is_struct(metrics1.timestamp, DateTime)
      assert is_struct(metrics2.timestamp, DateTime)
    end
  end
end
