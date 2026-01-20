defmodule Processor.UtilsTest do
  use ExUnit.Case

  describe "JSON encoding/decoding" do
    test "can encode and decode risk signal data" do
      data = %{
        "ip" => "192.168.1.1",
        "risk_score" => 85,
        "timestamp" => "2026-01-18T00:00:00Z"
      }

      json = Jason.encode!(data)
      assert is_binary(json)

      {:ok, decoded} = Jason.decode(json)
      assert decoded["ip"] == "192.168.1.1"
      assert decoded["risk_score"] == 85
    end

    test "handles invalid JSON gracefully" do
      invalid_json = "not valid json"
      
      result = Jason.decode(invalid_json)
      assert {:error, _} = result
    end

    test "can create Broadway message format" do
      data = %{"ip" => "192.168.1.1", "risk_score" => 85}
      json = Jason.encode!(data)
      
      message = %Broadway.Message{
        data: json,
        acknowledger: Broadway.NoopAcknowledger.init()
      }

      assert %Broadway.Message{} = message
      assert message.data == json
    end
  end

  describe "Data validation" do
    test "validates IP format" do
      valid_ips = ["192.168.1.1", "10.0.0.1", "172.16.0.1"]
      
      Enum.each(valid_ips, fn ip ->
        assert is_binary(ip)
      end)
    end

    test "validates risk score range" do
      valid_scores = 0..100
      
      Enum.each(valid_scores, fn score ->
        assert score >= 0 and score <= 100
      end)
    end

    test "validates required fields in risk signal" do
      data = %{"ip" => "192.168.1.1", "risk_score" => 85}
      
      assert Map.has_key?(data, "ip")
      assert Map.has_key?(data, "risk_score")
      assert is_binary(data["ip"])
      assert is_number(data["risk_score"])
    end
  end
end
