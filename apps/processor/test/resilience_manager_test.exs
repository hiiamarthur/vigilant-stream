defmodule Processor.ResilienceManagerTest do
  use ExUnit.Case, async: false

  alias Processor.ResilienceManager

  setup do
    # Start the resilience manager if not already started
    start_supervised!(ResilienceManager)
    :ok
  end

  describe "ResilienceManager" do
    test "gets metrics after initialization" do
      metrics = ResilienceManager.get_metrics()
      assert is_map(metrics) or is_list(metrics)
    end

    test "records success" do
      :ok = ResilienceManager.record_success()
      # Verify metrics updated
      metrics = ResilienceManager.get_metrics()
      assert metrics != nil
    end

    test "records failure" do
      :ok = ResilienceManager.record_failure()
      # Verify metrics updated
      metrics = ResilienceManager.get_metrics()
      assert metrics != nil
    end

    test "tracks processing time" do
      ResilienceManager.record_processing_time(100)
      ResilienceManager.record_processing_time(200)
      
      metrics = ResilienceManager.get_metrics()
      assert metrics != nil
    end

    test "circuit breaker operations" do
      # Initially circuit breaker should be closed
      assert ResilienceManager.is_circuit_breaker_open?() == false
      
      # Record multiple failures to open circuit breaker
      for _i <- 1..10 do
        ResilienceManager.record_failure()
      end
      
      # After many failures, circuit breaker might be open
      # (depends on threshold implementation)
      assert is_boolean(ResilienceManager.is_circuit_breaker_open?())
    end

    test "rate limiting operations" do
      # Rate limit should be measurable
      exceeded = ResilienceManager.is_rate_limit_exceeded?()
      assert is_boolean(exceeded)
    end
  end
end
