import Config

config :app, App.Repo,
  database: Path.expand("../_build/test/app.db", __DIR__),
  pool: Ecto.Adapters.SQL.Sandbox,
  # In the sandbox, running the migrations takes two connections. Two cannot switch a new file to SQLite's
  # write-ahead log at once, so the tests do without it.
  pool_size: 2,
  journal_mode: :memory

config :app, AppWeb.Endpoint,
  server: false,
  secret_key_base: String.duplicate("only for the tests ", 4)

config :app, session_watch_by_hand: true

# Quick, and no use outside the tests.
config :pbkdf2_elixir, rounds: 1

config :logger, level: :warning
