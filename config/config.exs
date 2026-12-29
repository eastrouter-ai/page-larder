import Config

config :app, ecto_repos: [App.Repo]

# SQLite has one writer at a time. With one connection, writers wait for each other instead of failing with "busy".
# They wait up to some seconds, on a busy computer too, before one is refused.
config :app, App.Repo, pool_size: 1, queue_target: 5_000

config :app, AppWeb.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  pubsub_server: App.PubSub,
  render_errors: [formats: [html: AppWeb.ErrorHTML], layout: false]

config :phoenix, :json_library, Jason

# Never in the log, also as part of a longer name.
config :phoenix, :filter_parameters, ["password", "token"]

# How much work it is to try a password.
config :pbkdf2_elixir, rounds: 210_000

config :esbuild,
  version: "0.25.4",
  app: [
    args: ~w(js/app.js css/base.css css/page.css --bundle --minify --target=es2022
      --outdir=../priv/static/built --entry-names=[name] --external:/design/*),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

import_config "#{config_env()}.exs"
