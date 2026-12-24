defmodule AppWeb.UserSocket do
  use Phoenix.Socket

  channel "page:*", AppWeb.PageChannel

  @doc "What the page of this user connects with, within a minute."
  def token(user, options \\ []) do
    Phoenix.Token.sign(AppWeb.Endpoint, "socket", {user.id, user.session_version}, options)
  end

  @impl true
  def connect(_params, socket, %{auth_token: token}) do
    with {:ok, {id, version} = session} <-
           Phoenix.Token.verify(AppWeb.Endpoint, "socket", token, max_age: 60),
         %{} <- App.Accounts.user(id, version) do
      AppWeb.SessionWatch.opened(session)
      {:ok, assign(socket, owner_id: id, session: session)}
    else
      _ -> :error
    end
  end

  # Every socket of a session has the same id, so that they can be closed together when it ends.
  @impl true
  def id(socket), do: AppWeb.SessionWatch.socket_id(socket.assigns.session)
end
