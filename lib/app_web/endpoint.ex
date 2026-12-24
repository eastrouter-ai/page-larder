defmodule AppWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :app

  socket "/socket", AppWeb.UserSocket, websocket: true, longpoll: false, auth_token: true

  plug Plug.Static, at: "/", from: :app

  if code_reloading? do
    plug Phoenix.CodeReloader
  end

  plug Plug.Head
  plug :session
  plug Plug.Parsers, parsers: [:urlencoded], pass: ["*/*"], length: 10_000
  plug AppWeb.Router

  # The cookie is signed, so it cannot be changed, but it can be read: nothing secret goes in. Its name has the app's
  # name in it, because a browser sends the cookies of all apps on localhost to each of them.
  defp session(conn, _options) do
    options = [
      store: :cookie,
      key: "page-larder_session",
      signing_salt: "session",
      same_site: "Lax",
      http_only: true,
      secure: config(:url)[:scheme] == "https",
      max_age: 90 * 24 * 60 * 60
    ]

    Plug.Session.call(conn, Plug.Session.init(options))
  end
end
