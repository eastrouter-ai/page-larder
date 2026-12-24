import Config

config :app, App.Repo, database: Path.expand("../_build/dev/app.db", __DIR__)

config :app, AppWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4000],
  secret_key_base: String.duplicate("only for development ", 4),
  code_reloader: true,
  debug_errors: true
