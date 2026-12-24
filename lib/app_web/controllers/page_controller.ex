defmodule AppWeb.PageController do
  use Phoenix.Controller, formats: [:html]

  def home(%{assigns: %{current_user: nil}} = conn, _params), do: redirect(conn, to: "/log-in")

  def home(%{assigns: %{current_user: user}} = conn, _params) do
    # Puts a token into the session, so that the browser has its cookie from the start. Otherwise requests that the page
    # sends at the same moment would each get a session of their own, and the last one would win.
    Plug.CSRFProtection.get_csrf_token()
    render(conn, :home, owner_id: user.id, user: user, token: AppWeb.UserSocket.token(user))
  end
end
