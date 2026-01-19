defmodule Processor.TestProducer do
  @moduledoc """
  A test producer that can inject messages into Broadway for testing
  This simulates messages coming from RabbitMQ
  """

  use GenStage

  @doc """
  Start the test producer
  """
  def start_link(opts) do
    GenStage.start_link(__MODULE__, opts)
  end

  @doc """
  Inject a test message
  """
  def inject_message(producer_pid, message_data) do
    GenServer.cast(producer_pid, {:inject_message, message_data})
  end

  @doc """
  Inject multiple test messages
  """
  def inject_messages(producer_pid, message_list) do
    GenServer.cast(producer_pid, {:inject_messages, message_list})
  end

  ## GenStage Callbacks

  @impl true
  def init(_opts) do
    {:producer, %{queue: :queue.new(), demand: 0}}
  end

  @impl true
  def handle_demand(demand, state) do
    {messages, new_queue} = take_messages(state.queue, demand, [])
    {:noreply, messages, %{state | queue: new_queue, demand: state.demand + demand - length(messages)}}
  end

  @impl true
  def handle_cast({:inject_message, message_data}, state) do
    message = create_broadway_message(message_data)
    new_queue = :queue.in(message, state.queue)

    # If there's demand, send messages immediately
    {messages, final_queue} = take_messages(new_queue, state.demand, [])

    {:noreply, messages, %{state | queue: final_queue, demand: state.demand - length(messages)}}
  end

  @impl true
  def handle_cast({:inject_messages, message_list}, state) do
    messages = Enum.map(message_list, &create_broadway_message/1)
    new_queue = Enum.reduce(messages, state.queue, fn msg, acc -> :queue.in(msg, acc) end)

    # If there's demand, send messages immediately
    {send_messages, final_queue} = take_messages(new_queue, state.demand, [])

    {:noreply, send_messages, %{state | queue: final_queue, demand: state.demand - length(send_messages)}}
  end

  # Helper function to create Broadway message format
  defp create_broadway_message(data) do
    json_data = Jason.encode!(data)
    %Broadway.Message{
      data: json_data,
      acknowledger: Broadway.NoopAcknowledger.init()
    }
  end

  # Helper function to take messages from queue
  defp take_messages(queue, 0, acc), do: {Enum.reverse(acc), queue}
  defp take_messages(queue, demand, acc) do
    case :queue.out(queue) do
      {{:value, message}, new_queue} ->
        take_messages(new_queue, demand - 1, [message | acc])
      {:empty, queue} ->
        {Enum.reverse(acc), queue}
    end
  end
end