defmodule Processor.Tester do
  @moduledoc """
  Helper functions to test message processing
  """

  @doc """
  Send a single test message to Broadway
  """
  def send_test_message do
    message_data = %{
      "ip" => "192.168.1.#{:rand.uniform(255)}",
      "risk_score" => :rand.uniform(100),
      "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "device_id" => "test_device_#{:rand.uniform(1000)}"
    }

    IO.puts("\n🧪 [TEST] Sending test message to Broadway...")
    IO.puts("📤 [TEST] Message: #{inspect(message_data)}")

    case get_producer_pid() do
      {:ok, pid} ->
        Processor.TestProducer.inject_message(pid, message_data)
        IO.puts("✅ [TEST] Message sent to Broadway producer")
        :ok
      {:error, reason} ->
        IO.puts("❌ [TEST] Failed to send message: #{reason}")
        :error
    end
  end

  @doc """
  Send multiple test messages to Broadway
  """
  def send_test_batch(count \\ 5) do
    messages =
      1..count
      |> Enum.map(fn i ->
        %{
          "ip" => "192.168.1.#{:rand.uniform(255)}",
          "risk_score" => :rand.uniform(100),
          "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601(),
          "device_id" => "batch_device_#{i}",
          "batch_id" => "test_batch_#{:rand.uniform(1000)}"
        }
      end)

    IO.puts("\n🧪 [TEST] Sending batch of #{count} messages to Broadway...")

    case get_producer_pid() do
      {:ok, pid} ->
        Processor.TestProducer.inject_messages(pid, messages)
        IO.puts("✅ [TEST] Batch of #{count} messages sent to Broadway producer")
        :ok
      {:error, reason} ->
        IO.puts("❌ [TEST] Failed to send batch: #{reason}")
        :error
    end
  end

  @doc """
  Send messages that simulate your emitter output
  """
  def send_emitter_like_messages(count \\ 3) do
    # These match the format from your Python emitter
    messages =
      1..count
      |> Enum.map(fn _i ->
        %{
          "ip" => "192.168.1.#{:rand.uniform(255)}",
          "risk_score" => :rand.uniform(100)
          # Note: no timestamp - will be added by processor like real emitter
        }
      end)

    IO.puts("\n🧪 [TEST] Sending emitter-like messages...")

    case get_producer_pid() do
      {:ok, pid} ->
        Processor.TestProducer.inject_messages(pid, messages)
        IO.puts("✅ [TEST] Emitter-like messages sent")
        :ok
      {:error, reason} ->
        IO.puts("❌ [TEST] Failed: #{reason}")
        :error
    end
  end

  @doc """
  Get the Broadway producer PID
  """
  defp get_producer_pid do
    try do
      [producer_name] = Broadway.producer_names(Processor.Consumer)
      pid = Process.whereis(producer_name)
      if pid, do: {:ok, pid}, else: {:error, "Producer not found"}
    rescue
      _ -> {:error, "Broadway consumer not running"}
    end
  end

  @doc """
  Check Broadway status
  """
  def status do
    IO.puts("\n📊 [BROADWAY STATUS]")

    case Process.whereis(Processor.Consumer) do
      nil ->
        IO.puts("❌ Broadway Consumer: Not running")
        :not_running
      pid ->
        IO.puts("✅ Broadway Consumer: Running (#{inspect(pid)})")

        try do
          producers = Broadway.producer_names(Processor.Consumer)
          IO.puts("✅ Producers: #{inspect(producers)}")

          processor_names = Broadway.processor_names(Processor.Consumer)
          IO.puts("✅ Processors: #{inspect(processor_names)}")

          batcher_names = Broadway.batcher_names(Processor.Consumer)
          IO.puts("✅ Batchers: #{inspect(batcher_names)}")

          :running
        rescue
          error ->
            IO.puts("⚠️  Error getting Broadway info: #{inspect(error)}")
            :error
        end
    end
  end
end