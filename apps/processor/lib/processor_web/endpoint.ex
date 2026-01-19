defmodule ProcessorWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :processor

  # Configuration
  @config [
    http: [ip: {127, 0, 0, 1}, port: 4000],
    server: true,
    url: [host: "localhost", port: 4000],
    secret_key_base: "very_secret_key_base_for_development_only_dont_use_in_production",
    pubsub_server: Processor.PubSub
  ]

  # Override the default configuration loading
  def init(_key, config) do
    {:ok, Keyword.merge(config, @config)}
  end

  # The Session is required for LiveView
  @session_options [
    store: :cookie,
    key: "_vigilant_stream_key",
    signing_salt: "high_security_salt"
  ]

  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]]

  plug Plug.Static,
    at: "/",
    from: :processor,
    gzip: false,
    only: ~w(css fonts images js favicon.ico robots.txt)

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Jason

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug ProcessorWeb.Router
end