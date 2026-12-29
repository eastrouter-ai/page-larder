defmodule AppWeb.SessionController do
  @moduledoc "Signing up, logging in and out. Plain forms, because only an HTTP response can set a safe cookie."
  use Phoenix.Controller, formats: [:html, :json]

  import Plug.Conn

  alias App.Accounts
  alias AppWeb.{SessionWatch, UserSocket}

  def log_in_form(conn, _params) do
    cond do
      account?(conn) -> redirect(conn, to: "/")
      Accounts.owner?() -> show(conn, :log_in)
      true -> redirect(conn, to: "/sign-up")
    end
  end

  def log_in(conn, params) do
    {email, password} = fields(params)

    case Accounts.log_in(email, password, get_session(conn, :known_email)) do
      {:ok, user} -> start_session(conn, user)
      refused -> refuse(conn, :log_in, email, missing(password, refused))
    end
  end

  # A form without a password is tried like any other, and told what it lacks.
  defp missing("", {:error, "Email address and password" <> _}),
    do: {:error, "Enter your password."}

  defp missing(_password, refused), do: refused

  def sign_up_form(conn, _params) do
    cond do
      account?(conn) -> redirect(conn, to: "/")
      Accounts.sign_ups_open?() -> show(conn, :sign_up)
      true -> redirect(conn, to: "/log-in")
    end
  end

  def sign_up(conn, params) do
    {email, password} = fields(params)

    case Accounts.sign_up(email, password) do
      {:ok, user} ->
        # The first account ends the demo user.
        with %{role: "demo"} = demo <- conn.assigns.current_user, do: SessionWatch.close(demo)
        start_session(conn, user)

      refused ->
        refuse(conn, :sign_up, email, refused)
    end
  end

  def log_out(conn, _params) do
    if account?(conn) do
      Accounts.end_sessions(conn.assigns.current_user)
      SessionWatch.close(conn.assigns.current_user)
    end

    known_email = get_session(conn, :known_email)
    conn |> new_session() |> put_session(:known_email, known_email) |> redirect(to: "/")
  end

  @doc "What app.js needs to connect again. Without a user both are null."
  def socket_token(conn, _params) do
    user = conn.assigns.current_user

    json(conn, %{
      topic: user && "page:#{user.id}",
      token: user && UserSocket.token(user)
    })
  end

  defp start_session(conn, user) do
    conn
    |> new_session()
    |> put_session(:user_id, user.id)
    |> put_session(:session_version, user.session_version)
    |> put_session(:known_email, user.email)
    |> redirect(to: "/")
  end

  # Nothing that somebody may have put into the old session is of use in the new one.
  defp new_session(conn) do
    Plug.CSRFProtection.delete_csrf_token()
    conn |> configure_session(renew: true) |> clear_session()
  end

  defp account?(conn), do: match?(%{role: role} when role != "demo", conn.assigns.current_user)

  # A form that was not made by a browser may have anything in it.
  defp fields(params) do
    {text(params["email"]), text(params["password"])}
  end

  defp text(value), do: if(is_binary(value), do: value, else: "")

  defp refuse(conn, form, email, refused) do
    {status, message} =
      case refused do
        {:error, message} -> {422, message}
        :busy -> {503, "page-larder is busy. Try again in a moment."}
      end

    conn |> put_status(status) |> show(form, email, message)
  end

  defp show(conn, form, email \\ "", problem \\ nil) do
    other = other(form)

    options = [
      email: email,
      problem: problem,
      at: at(problem),
      new: form == :sign_up,
      first: not Accounts.owner?(),
      other: other
    ]

    case form do
      :log_in -> render(conn, :form, [title: "Log in", path: "/log-in"] ++ options)
      :sign_up -> render(conn, :form, [title: "Create account", path: "/sign-up"] ++ options)
    end
  end

  # The field that a message is about, so that it stands there. nil for the form as a whole.
  defp at(nil), do: nil

  defp at(message) do
    cond do
      message =~ ~r/\A(Enter a full email|That email|There is an account)/ -> :email
      message =~ ~r/\A(The password|Enter your password)/ -> :password
      true -> nil
    end
  end

  # The way to the other form, where it leads somewhere.
  defp other(:log_in),
    do: if(Accounts.sign_ups_open?(), do: {"/sign-up", "Create one", "No account yet?"})

  defp other(:sign_up),
    do: if(Accounts.owner?(), do: {"/log-in", "Log in", "You have an account already?"})
end
