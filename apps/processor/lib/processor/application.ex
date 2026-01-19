defmodule Processor.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      # Enhanced supervisor with fault tolerance, back pressure, and monitoring
      # This replaces the basic consumer with a comprehensive resilience system
      {Processor.SupervisorEnhanced, []},
      {Phoenix.PubSub, name: Processor.PubSub},
      {ProcessorWeb.Endpoint, []}

    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Processor.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
