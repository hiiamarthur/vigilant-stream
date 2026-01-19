defmodule Processor.Monitor do
  @moduledoc """
  Monitoring utilities for the Processor application
  """

  @doc """
  Get a status report of the application
  """
  def status do
    IO.puts("\n📊 PROCESSOR STATUS REPORT")
    IO.puts("=" <> String.duplicate("=", 40))

    # Check if application is running
    app_status = case Application.get_application(__MODULE__) do
      {:ok, app} -> "✅ Running (#{app})"
      nil -> "❌ Not running"
    end
    IO.puts("Application: #{app_status}")

    # Check supervisor
    case Process.whereis(Processor.Supervisor) do
      nil ->
        IO.puts("Supervisor: ❌ Not found")
      pid ->
        IO.puts("Supervisor: ✅ Running (#{inspect(pid)})")
        show_children()
    end

    # Check Broadway consumer
    case Process.whereis(Processor.Consumer) do
      nil ->
        IO.puts("Broadway Consumer: ❌ Not running")
      pid ->
        IO.puts("Broadway Consumer: ✅ Running (#{inspect(pid)})")
        show_broadway_info(pid)
    end

    # System stats
    IO.puts("\n📈 SYSTEM STATS")
    IO.puts("=" <> String.duplicate("=", 40))
    IO.puts("Process count: #{:erlang.system_info(:process_count)}")

    mem = :erlang.memory()
    IO.puts("Memory usage:")
    IO.puts("  Total: #{format_bytes(mem[:total])}")
    IO.puts("  Processes: #{format_bytes(mem[:processes])}")
    IO.puts("  System: #{format_bytes(mem[:system])}")

    :ok
  end

  @doc """
  Show supervisor children
  """
  def show_children do
    children = Supervisor.which_children(Processor.Supervisor)
    IO.puts("\nSupervised children:")
    Enum.each(children, fn {id, pid, type, _modules} ->
      status = if pid == :undefined, do: "❌", else: "✅"
      IO.puts("  #{status} #{id} (#{type}) - #{inspect(pid)}")
    end)
  end

  @doc """
  Show Broadway consumer info
  """
  def show_broadway_info(pid) do
    info = Process.info(pid, [:message_queue_len, :memory, :reductions])
    IO.puts("\nBroadway info:")
    IO.puts("  Message queue: #{info[:message_queue_len]} messages")
    IO.puts("  Memory: #{format_bytes(info[:memory])}")
    IO.puts("  Reductions: #{info[:reductions]}")
  end

  @doc """
  Test message processing through Broadway
  """
  def test_message do
    IO.puts("\n🧪 BROADWAY MESSAGE TEST")
    IO.puts("=" <> String.duplicate("=", 40))

    # Use the tester module for actual Broadway testing
    Processor.Tester.send_test_message()
  end

  @doc """
  Test batch processing
  """
  def test_batch(count \\ 3) do
    IO.puts("\n🧪 BROADWAY BATCH TEST")
    IO.puts("=" <> String.duplicate("=", 40))

    Processor.Tester.send_test_batch(count)
  end

  # Helper function to format bytes
  defp format_bytes(bytes) when bytes < 1024, do: "#{bytes} B"
  defp format_bytes(bytes) when bytes < 1024 * 1024, do: "#{Float.round(bytes / 1024, 2)} KB"
  defp format_bytes(bytes), do: "#{Float.round(bytes / (1024 * 1024), 2)} MB"
end
