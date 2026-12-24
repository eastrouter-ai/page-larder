import Config

host = System.get_env("PHX_HOST", "localhost")

# Other web pages in the visitor's browser may not talk to the app.
config :app, AppWeb.Endpoint, check_origin: ["//localhost", "//127.0.0.1", "//#{host}"]

# In the tests sign-up is closed after the first account, whatever is set in the shell they run in.
config :app, App.Accounts,
  allow_sign_ups: config_env() != :test and System.get_env("ALLOW_SIGNUPS") == "true"

if config_env() == :prod do
  config :app, App.Repo, database: "/data/app.db"

  config :app, AppWeb.Endpoint,
    http: [ip: {0, 0, 0, 0}, port: 4000],
    url: [host: host, port: String.to_integer(System.get_env("PORT", "4000"))],
    secret_key_base: App.Release.secret("/data")

  # The browser then sends the cookie over https only, see AppWeb.Endpoint.
  if System.get_env("PHX_SCHEME") == "https" do
    config :app, AppWeb.Endpoint, url: [scheme: "https", port: 443]
  end
end
