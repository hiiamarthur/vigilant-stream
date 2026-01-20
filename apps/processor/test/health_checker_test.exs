defmodule Processor.HealthCheckerTest do
  use ExUnit.Case, async: false

  alias Processor.HealthChecker

  setup do
    # Start health checker if not already started
    if Process.whereis(HealthChecker) == nil do
      start_supervised!(HealthChecker)
    end
    :ok
  end

  describe "HealthChecker" do
    test "can get status" do
      status = HealthChecker.get_status()
      
      assert is_map(status)
      assert Map.has_key?(status, :status)
      assert Map.has_key?(status, :consecutive_failures)
      assert Map.has_key?(status, :last_check)
      assert status.status in [:healthy, :unhealthy]
    end

    test "status has correct structure" do
      status = HealthChecker.get_status()
      
      assert is_integer(status.consecutive_failures)
      assert status.consecutive_failures >= 0
      assert is_nil(status.last_check) or is_struct(status.last_check, DateTime)
    end

    test "handles status change notification" do
      # This test verifies the health checker responds to status calls
      status1 = HealthChecker.get_status()
      
      # Wait a bit and check again
      Process.sleep(100)
      status2 = HealthChecker.get_status()
      
      # Status should still be valid
      assert status2.status in [:healthy, :unhealthy]
      assert is_map(status2)
    end
  end

  describe "Health check functions" do
    test "performs health checks" do
      # Health checker should perform checks periodically
      # We can verify it responds to get_status calls
      status = HealthChecker.get_status()
      
      assert is_map(status)
      assert status.status in [:healthy, :unhealthy]
    end
  end
end
