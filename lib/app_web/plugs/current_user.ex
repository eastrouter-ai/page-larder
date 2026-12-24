defmodule AppWeb.CurrentUser do
  @moduledoc "Puts the user into `conn.assigns.current_user`: who is logged in, the demo user, or nil."
  import Plug.Conn

  alias App.Accounts

  def init(options), do: options

  def call(conn, _options) do
    user = Accounts.user(get_session(conn, :user_id), get_session(conn, :session_version))

    conn
    |> assign(:current_user, user || Accounts.demo())
    # After a log-out, "Back" must not show the page again.
    |> put_resp_header("cache-control", "no-store")
  end
end
