import Config

config :processor, ProcessorWeb.Endpoint,
  url: [host: "localhost"],
  http: [port: 4000],
  server: true,
  pubsub_server: Processor.PubSub,
  live_view: [signing_salt: "something_very_secret_and_random"],
  secret_key_base: "very_secret_key_base_for_development_only_dont_use_in_production"

config :phoenix, :json_library, Jason

config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]
