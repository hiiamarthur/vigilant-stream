defmodule Processor.ConsumerTest do
  use ExUnit.Case, async: false
  import Broadway.Message

  alias Processor.Consumer
  alias Broadway.Message

  describe "Consumer message processing" do
    test "handles valid JSON message" do
      json_data = Jason.encode!(%{"ip" => "192.168.1.1", "risk_score" => 85})
      
      message = %Message{
        data: json_data,
        acknowledger: Broadway.NoopAcknowledger.init()
      }

      result = Consumer.handle_message(:default, message, %{})
      
      assert %Message{} = result
      assert result.batch_key == :storage
    end

    test "handles invalid JSON message" do
      invalid_json = "not valid json"
      
      message = %Message{
        data: invalid_json,
        acknowledger: Broadway.NoopAcknowledger.init()
      }

      result = Consumer.handle_message(:default, message, %{})
      
      # Should return failed message
      assert %Message{} = result
      assert result.status == :failed
    end

    test "adds processed_at timestamp" do
      json_data = Jason.encode!(%{"ip" => "192.168.1.1", "risk_score" => 85})
      
      message = %Message{
        data: json_data,
        acknowledger: Broadway.NoopAcknowledger.init()
      }

      result = Consumer.handle_message(:default, message, %{})
      
      decoded = Jason.decode!(result.data)
      assert Map.has_key?(decoded, "processed_at")
      assert decoded["ip"] == "192.168.1.1"
      assert decoded["risk_score"] == 85
    end

    test "handles batch processing" do
      messages = [
        %Message{data: Jason.encode!(%{"ip" => "1.1.1.1", "risk_score" => 50}), acknowledger: Broadway.NoopAcknowledger.init()},
        %Message{data: Jason.encode!(%{"ip" => "2.2.2.2", "risk_score" => 75}), acknowledger: Broadway.NoopAcknowledger.init()}
      ]

      result = Consumer.handle_batch(:storage, messages, %{}, %{})
      
      assert length(result) == 2
      assert is_list(result)
    end
  end
end
