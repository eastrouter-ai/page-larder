defmodule AppWeb.SessionControllerTest do
  use AppWeb.ChannelCase

  import Phoenix.ConnTest, except: [connect: 2, connect: 3]
  import Plug.Conn

  alias App.Accounts
  alias AppWeb.{SessionWatch, UserSocket}
  alias Phoenix.Socket.Broadcast

  @cookie "page-larder_session"
  @ada %{"email" => "ada@example.com", "password" => "correct horse battery"}

  # What a browser does: opens the page with the form, and sends it with the token in it.
  defp submit(conn, page, path, fields) do
    conn = get(conn, page)
    send_form(conn, path, Map.put(fields, "_csrf_token", csrf_token(conn)))
  end

  defp csrf_token(conn) do
    [_, token] = Regex.run(~r/name="_csrf_token" value="([^"]+)"/, html_response(conn, 200))
    token
  end

  # Without the second line, forms in tests need no token.
  defp send_form(conn, path, fields) do
    conn |> recycle() |> put_private(:plug_skip_csrf_protection, false) |> post(path, fields)
  end

  defp sign_up(conn, fields \\ @ada), do: submit(conn, "/sign-up", "/sign-up", fields)
  defp log_in(conn, fields \\ @ada), do: submit(conn, "/log-in", "/log-in", fields)
  defp log_out(conn), do: submit(conn, "/", "/log-out", %{})

  defp page(conn), do: conn |> get("/") |> html_response(200)
  defp socket_token(conn), do: conn |> get("/socket-token") |> json_response(200)

  # The test then gets what the process of a real socket gets. "disconnect" is what closes it.
  defp open_socket(token), do: connect(UserSocket, %{}, connect_info: %{auth_token: token})

  describe "the first visit" do
    test "is as the demo user, and offers an account" do
      demo = Accounts.demo()
      page = page(build_conn())
      assert page =~ ~s(data-topic="page:#{demo.id}")
      assert page =~ ~s(<a href="/sign-up">Create an account</a>)
      refute page =~ "Log out"
      form = build_conn() |> get("/sign-up") |> html_response(200)

      assert form =~ ~s(<button class="btn">Create account</button>)

      assert form =~ ~r/name="email"[^>]*autofocus/
      assert form =~ ~s(name="email")
    end

    test "is the log-in page once there is an account" do
      sign_up(build_conn())
      conn = get(build_conn(), "/")
      assert redirected_to(conn) == "/log-in"
      page = conn |> get("/log-in") |> html_response(200)
      refute page =~ "Create an account"
      assert %{"topic" => nil, "token" => nil} = socket_token(build_conn())
      # A form that is closed is not shown.
      assert redirected_to(get(build_conn(), "/sign-up")) == "/log-in"
    end
  end

  describe "signing up" do
    test "logs in at once and closes the pages of the demo user" do
      %{"token" => token} = socket_token(build_conn())
      {:ok, demo_socket} = open_socket(token)

      conn = sign_up(build_conn())
      assert redirected_to(conn) == "/"
      page = page(conn)
      assert page =~ "ada@example.com"
      assert page =~ "Log out"
      refute page =~ "Create an account"

      topic = demo_socket.id
      assert_receive %Broadcast{topic: ^topic, event: "disconnect"}
      assert open_socket(token) == :error
      # Another tab of the same browser learns that it belongs to someone else now.
      assert socket_token(conn)["topic"] != "page:#{demo_socket.assigns.owner_id}"
    end

    test "is refused on the server when it is closed" do
      # Opened before the first account was made.
      late = get(build_conn(), "/sign-up")
      token = csrf_token(late)
      sign_up(build_conn())

      eve = %{@ada | "email" => "eve@example.com"}
      conn = send_form(late, "/sign-up", Map.put(eve, "_csrf_token", token))
      assert html_response(conn, 422) =~ "Sign-up is closed."
      assert redirected_to(get(conn, "/")) == "/log-in"
    end

    test "says what is wrong and keeps the address" do
      page = build_conn() |> sign_up(%{@ada | "password" => "short"}) |> html_response(422)
      assert page =~ "The password needs 10 to 200 characters."
      assert page =~ ~s(value="ada@example.com")
      refute page =~ ~s(value="short")
      assert page =~ ~r/name="password"[^>]*autofocus/
    end
  end

  describe "logging in" do
    setup do
      sign_up(build_conn())
      :ok
    end

    test "with a wrong password says so and keeps the address, as text" do
      conn = log_in(build_conn(), %{"email" => ~s("><b>x), "password" => "wrong password"})
      page = html_response(conn, 422)
      assert page =~ "Email address and password don’t belong together."
      assert page =~ ~s(value="&quot;&gt;&lt;b&gt;x")
      assert redirected_to(get(conn, "/")) == "/log-in"
    end

    test "gives a cookie that scripts and other sites cannot use" do
      conn = log_in(build_conn())
      assert page(conn) =~ "ada@example.com"
      cookie = conn.resp_cookies[@cookie]
      assert %{same_site: "Lax", secure: false} = cookie
      assert Map.get(cookie, :http_only, true)
      assert [set] = get_resp_header(conn, "set-cookie")
      assert set =~ "HttpOnly"
      assert set =~ "SameSite=Lax"
      refute set =~ "secure"
    end

    test "over https, the cookie is only sent over https" do
      url = @endpoint.config(:url)
      :ets.insert(@endpoint, {:url, Keyword.put(url, :scheme, "https")})
      on_exit(fn -> :ets.insert(@endpoint, {:url, url}) end)
      assert log_in(build_conn()).resp_cookies[@cookie].secure
    end

    test "starts a new session: what was known of the old one is worth nothing" do
      before = get(build_conn(), "/log-in")
      token = csrf_token(before)
      conn = send_form(before, "/log-in", Map.put(@ada, "_csrf_token", token))
      assert redirected_to(conn) == "/"

      assert_error_sent 403, fn ->
        send_form(conn, "/log-out", %{"_csrf_token" => token})
      end
    end

    test "strange forms are refused like a form without a password" do
      for fields <- [%{}, %{"email" => %{"a" => "b"}, "password" => ["x"]}] do
        assert build_conn() |> log_in(fields) |> html_response(422) =~ "Enter your password."
      end
    end

    test "pages are not kept by the browser" do
      conn = log_in(build_conn())

      for path <- ["/", "/socket-token"] do
        assert conn |> get(path) |> get_resp_header("cache-control") == ["no-store"]
      end
    end
  end

  test "every form needs its token, and says what to do without it" do
    for path <- ["/sign-up", "/log-in", "/log-out"] do
      {403, _, page} = assert_error_sent 403, fn -> send_form(build_conn(), path, @ada) end
      assert page =~ "This page was open for too long."
    end

    assert Accounts.sign_ups_open?()
  end

  test "logging out ends the session everywhere: other browsers, an old cookie, open sockets, unused tokens" do
    here = sign_up(build_conn())
    there = log_in(build_conn())
    %{"token" => token} = socket_token(there)
    {:ok, socket} = open_socket(token)

    conn = log_out(here)
    assert redirected_to(conn) == "/"
    assert redirected_to(get(conn, "/")) == "/log-in"
    # `here` still has the cookie from before.
    assert redirected_to(get(here, "/")) == "/log-in"
    assert redirected_to(get(there, "/")) == "/log-in"
    assert open_socket(token) == :error

    topic = socket.id
    assert_receive %Broadcast{topic: ^topic, event: "disconnect"}
  end

  test "a new password from outside the app closes open sockets soon" do
    conn = sign_up(build_conn())
    {:ok, socket} = open_socket(socket_token(conn)["token"])
    topic = socket.id

    send(SessionWatch, :tick)
    :sys.get_state(SessionWatch)
    refute_received %Broadcast{topic: ^topic}

    {:ok, _} = Accounts.reset_password("ada@example.com")
    # What the timer does.
    send(SessionWatch, :tick)
    assert_receive %Broadcast{topic: ^topic, event: "disconnect"}
    # Again at the next one, for a socket that was only just opening. Then it is forgotten.
    send(SessionWatch, :tick)
    assert_receive %Broadcast{topic: ^topic, event: "disconnect"}
    send(SessionWatch, :tick)
    :sys.get_state(SessionWatch)
    refute_received %Broadcast{topic: ^topic}
    assert redirected_to(get(conn, "/")) == "/log-in"
  end

  @tag :capture_log
  test "a database that does not answer only delays the closing of sockets" do
    conn = sign_up(build_conn())
    {:ok, socket} = open_socket(socket_token(conn)["token"])
    {:ok, _} = Accounts.reset_password("ada@example.com")

    App.Repo.query!("ALTER TABLE users RENAME TO away")
    send(SessionWatch, :tick)
    # Waits for the tick, that cannot work without its table.
    :sys.get_state(SessionWatch)
    App.Repo.query!("ALTER TABLE away RENAME TO users")

    send(SessionWatch, :tick)
    topic = socket.id
    assert_receive %Broadcast{topic: ^topic, event: "disconnect"}
  end

  @tag :capture_log
  test "no socket outlives what watches over it" do
    conn = sign_up(build_conn())
    {:ok, socket} = open_socket(socket_token(conn)["token"])
    # All sockets run below the endpoint: when it starts again, they have to connect again.
    before = Process.whereis(@endpoint)
    ref = Process.monitor(before)
    Process.exit(Process.whereis(SessionWatch), :kill)
    assert_receive {:DOWN, ^ref, :process, ^before, _}
    # Answers once everything is running again.
    Supervisor.which_children(App.Supervisor)

    # And a log-out needs nobody to remember the socket.
    log_out(conn)
    topic = socket.id
    assert_receive %Broadcast{topic: ^topic, event: "disconnect"}
  end

  test "many log-ins at once are put off, and pages still load" do
    rounds = Application.fetch_env!(:pbkdf2_elixir, :rounds)
    on_exit(fn -> Application.put_env(:pbkdf2_elixir, :rounds, rounds) end)
    conn = sign_up(build_conn())
    # As slow as outside the tests.
    Application.put_env(:pbkdf2_elixir, :rounds, 210_000)

    burst =
      for n <- 1..(System.schedulers_online() * 10) do
        fields = %{"email" => "nobody#{n}@example.com", "password" => "wrong password"}
        Task.async(fn -> build_conn() |> post("/log-in", fields) |> Map.fetch!(:status) end)
      end

    Process.sleep(200)
    {microseconds, _} = :timer.tc(fn -> page(conn) end)
    statuses = burst |> Task.await_many(60_000) |> Enum.uniq() |> Enum.sort()
    assert statuses == [422, 503]
    assert microseconds < 5_000_000
  end

  test "a socket needs a token of this app, less than a minute old" do
    %{"token" => token, "topic" => "page:" <> id} = socket_token(build_conn())
    assert {:ok, socket} = open_socket(token)
    assert to_string(socket.assigns.owner_id) == id

    demo = Accounts.demo()
    old = UserSocket.token(demo, signed_at: System.system_time(:second) - 61)
    for bad <- [nil, "", "x", old, token <> "x"], do: assert(open_socket(bad) == :error)
  end

  test "passwords and tokens stay out of the log" do
    fields = %{"password" => "p", "_csrf_token" => "t", "email" => "e"}

    assert %{"password" => "[FILTERED]", "_csrf_token" => "[FILTERED]"} =
             Phoenix.Logger.filter_values(fields)
  end
end
