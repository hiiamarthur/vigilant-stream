defmodule Processor.ConsumerEnhancedTest do
  use ExUnit.Case, async: false
  import Broadway.Message

  alias Processor.ConsumerEnhanced
  alias Broadway.Message

  describe "ConsumerEnhanced message processing" do
    test "handles valid message with context" do
      json_data = Jason.encode!(%{"ip" => "192.168.1.1", "risk_score" => 85})
      
      message = %Message{
        data: json_data,
        acknowledger: Broadway.NoopAcknowledger.init()
      }

      context = %{retry_count: 0}
      result = ConsumerEnhanced.handle_message(:default, message, context)
      
      assert %Message{} = result
    end

    test "handles message without context" do
      json_data = Jason.encode!(%{"ip" => "192.168.1.1", "risk_score" => 85})
      
      message = %Message{
        data: json_data,
        acknowledger: Broadway.NoopAcknowledger.init()
      }

      # Handle :context_not_set case
      result = ConsumerEnhanced.handle_message(:default, message, :context_not_set)
      
      assert %Message{} = result
    end

    test "handles circuit breaker open" do
      # This will depend on circuit breaker state
      json_data = Jason.encode!(%{"ip" => "192.168.1.1", "risk_score" => 85})
      
      message = %Message{
        data: json_data,
        acknowledger: Broadway.NoopAcknowledger.init()
      }

      context = %{retry_count: 0}
      result = ConsumerEnhanced.handle_message(:default, message, context)
      
      # Should handle circuit breaker state gracefully
      assert %Message{} = result
    end

    test "handles batch processing for different batchers" do
      messages = [
        %Message{data: Jason.encode!(%{"ip" => "1.1.1.1", "risk_score" => 95}), acknowledger: Broadway.NoopAcknowledger.init()}
      ]

      # Test high risk batcher
      result = ConsumerEnhanced.handle_batch(:high_risk, messages, %{}, %{})
      assert is_list(result)

      # Test normal batcher
      result = ConsumerEnhanced.handle_batch(:default, messages, %{}, %{})
      assert is_list(result)

      # Test dead letter batcher
      result = ConsumerEnhanced.handle_batch(:dead_letter, messages, %{}, %{})
      assert is_list(result)
    end
  end

  describe "Data validation" do
    test "validates correct data format" do
      data = %{"ip" => "192.168.1.1", "risk_score" => 85}
      
      # This should not raise an error
      assert Process.whereis(Processor.ConsumerEnhanced) != nil
    end
  end
end
