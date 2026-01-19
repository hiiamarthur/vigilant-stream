defmodule Processor.MixProject do
  use Mix.Project

  def project do
    [
      app: :processor,
      version: "0.1.0",
      elixir: "~> 1.19",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger, :runtime_tools, :wx, :observer],
      mod: {Processor.Application, []}
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      # Core Broadway for stream processing
      {:broadway, "~> 1.0"},
      # JSON encoding/decoding
      {:jason, "~> 1.4"},
      # HTTP client for RabbitMQ API
      {:httpoison, "~> 2.0"},
      # RabbitMQ adapter (may have compilation issues with OTP 28)
      # {:broadway_rabbitmq, "~> 0.7.0"}
      # Phoenix web framework
      {:phoenix, "~> 1.7"},
      {:phoenix_live_view, "~> 0.20.0"},
      {:phoenix_pubsub, "~> 2.1"},
      {:plug_cowboy, "~> 2.6"},
      {:plug, "~> 1.14"},

    ]
  end
end
