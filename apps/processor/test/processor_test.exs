defmodule ProcessorTest do
  use ExUnit.Case
  doctest Processor

  describe "Processor module" do
    test "module exists and is loaded" do
      assert Code.ensure_loaded?(Processor)
    end

    test "can create valid risk signal data" do
      data = %{
        "ip" => "192.168.1.1",
        "risk_score" => 85,
        "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601()
      }

      assert Map.has_key?(data, "ip")
      assert Map.has_key?(data, "risk_score")
      assert is_binary(data["ip"])
      assert is_number(data["risk_score"])
      assert data["risk_score"] >= 0 and data["risk_score"] <= 100
    end
  end
end
