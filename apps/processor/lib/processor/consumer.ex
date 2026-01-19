defmodule Processor.Consumer do
  @moduledoc """
  Broadway consumer for processing risk signals from RabbitMQ

  This module demonstrates how to use Broadway for stream processing.
  F12 (Go to Definition) should work once dependencies are compiled.
  """

  use Broadway

  alias Broadway.Message

  @doc """
  Start the Broadway consumer
  """
  def start_link(_opts) do
    Broadway.start_link(__MODULE__,
      name: __MODULE__,
      producer: [
        # Using custom RabbitMQ producer that works around compilation issues
        module: {Processor.RabbitMQProducer, [
          queue: "risk_signals",
          poll_interval: 1000,  # Poll every 1 second
          qos: [
            prefetch_count: 10
          ]
        ]},
        concurrency: 1

      ],
      processors: [
        default: [
          concurrency: 10,
          min_demand: 5,
          max_demand: 10
        ]
      ],
      batchers: [
        default: [
          concurrency: 5,
          batch_size: 10,
          batch_timeout: 1000
        ],
        storage: [
          concurrency: 5,
          batch_size: 10,
          batch_timeout: 1000
        ]
      ]
    )
  end

  @doc """
  Process individual messages
  """
  @impl true
  def handle_message(:default, %Message{} = message, _context) do
    IO.puts("\n🎯 [BROADWAY] Received message in handle_message/3")

    # Decode the JSON payload
    case Jason.decode(message.data) do
      {:ok, %{"ip" => ip, "risk_score" => score} = data} ->
        IO.puts("✅ [BROADWAY] Processing risk signal: IP=#{ip}, Score=#{score}")
        IO.puts("📊 [BROADWAY] Raw data: #{inspect(data)}")

        # Add processing logic here
        processed_data = Map.put(data, "processed_at", DateTime.utc_now() |> DateTime.to_iso8601())

        IO.puts("🔄 [BROADWAY] Processed data: #{inspect(processed_data)}")

        # Encode back to JSON
        processed_json = Jason.encode!(processed_data)

        # Set batch key first, then update data
        # Using explicit assignment to ensure batch key is set correctly
        updated_message = Message.put_batch_key(message, :storage)
        final_message = Message.put_data(updated_message, processed_json)

        final_message

      {:error, reason} ->
        IO.puts("❌ [BROADWAY] Failed to decode message: #{inspect(reason)}")
        IO.puts("📄 [BROADWAY] Raw message data: #{inspect(message.data)}")
        Message.failed(message, reason)
    end
  end

  @doc """
  Handle batched messages for both :default and :storage batchers
  """
  @impl true
  def handle_batch(batcher, messages, batch_info, _context) when batcher in [:default, :storage] do
    IO.puts("\n🗂️  [BROADWAY BATCH] Processing batch of #{length(messages)} messages (batcher: #{batcher})")
    IO.puts("📋 [BROADWAY BATCH] Batch info: #{inspect(batch_info)}")

    # Extract processed data from messages (decode JSON back to maps)
    _processed_messages =
      messages
      |> Enum.map(fn msg ->
        case Jason.decode(msg.data) do
          {:ok, data} -> data
          {:error, _} -> msg.data  # Fallback if already decoded or not JSON
        end
      end)
      |> store_to_database()

    IO.puts("✅ [BROADWAY BATCH] Batch processing completed for #{batcher}")

    # Return successful messages
    messages
  end

  defp store_to_database(data_list) do
    # This is where you'd implement actual storage logic
    IO.puts("💾 [DATABASE] Storing #{length(data_list)} records to database")

    Enum.with_index(data_list, 1)
    |> Enum.each(fn {data, index} ->
      IO.puts("💾 [DATABASE] Record #{index}: #{inspect(data)}")
    end)

    IO.puts("💾 [DATABASE] All records stored successfully")
    data_list
  end
end
