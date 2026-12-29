defmodule App.AccountsTest do
  use AppWeb.ChannelCase

  alias App.{Accounts, Repo}
  alias App.Accounts.User

  @password "correct horse battery"
  @no_match {:error,
             "Email address and password don’t belong together. Check both and try again."}
  @closed {:error, "Sign-up is closed. Only the owner of this page-larder can give out accounts."}

  defp allow_sign_ups do
    before = Application.fetch_env!(:app, Accounts)
    on_exit(fn -> Application.put_env(:app, Accounts, before) end)
    Application.put_env(:app, Accounts, allow_sign_ups: true)
  end

  defp owner(email \\ "ada@example.com") do
    {:ok, owner} = Accounts.sign_up(email, @password)
    owner
  end

  # Runs `fun` right after the next query, in the middle of what the test calls.
  defp after_next_query(fun) do
    id = make_ref()
    :telemetry.attach(id, [:app, :repo, :query], &__MODULE__.run_once/4, {id, fun})
    on_exit(fn -> :telemetry.detach(id) end)
  end

  def run_once(_event, _measurements, _metadata, {id, fun}) do
    :telemetry.detach(id)
    fun.()
  end

  describe "the demo user" do
    test "is one user like any other, that nobody can log in as" do
      demo = Accounts.demo()
      assert %User{id: id, email: nil, password_hash: nil} = demo
      assert %User{id: ^id} = Accounts.demo()
      assert %User{id: ^id} = Accounts.user(id, demo.session_version)

      for email <- ["", "demo"], do: assert(Accounts.log_in(email, "", nil) == @no_match)
    end

    test "goes with the first account, and never comes back" do
      demo = Accounts.demo()
      owner = owner()

      refute owner.id == demo.id
      assert [%{id: only}] = Repo.all(User)
      assert only == owner.id
      assert Accounts.user(demo.id, demo.session_version) == nil
      assert Accounts.demo() == nil
    end

    test "stays, with its data, when signing up fails" do
      demo = Accounts.demo()
      assert {:error, _} = Accounts.sign_up("ada@example.com", "short")
      assert Accounts.demo().id == demo.id
    end
  end

  test "UserData.delete_all deletes from every table with an owner_id" do
    test = self()
    id = make_ref()
    send_query = fn _event, _measurements, %{query: query}, _config -> send(test, {id, query}) end
    :telemetry.attach(id, [:app, :repo, :query], send_query, nil)
    on_exit(fn -> :telemetry.detach(id) end)

    App.UserData.delete_all(0)
    :telemetry.detach(id)
    {:messages, messages} = Process.info(self(), :messages)
    queries = for {^id, query} <- messages, do: query

    %{rows: tables} =
      Repo.query!("""
      SELECT t.name FROM sqlite_master t, pragma_table_info(t.name) c
      WHERE t.type = 'table' AND c.name = 'owner_id'
      """)

    for [table] <- tables do
      assert Enum.any?(queries, &String.starts_with?(&1, ~s(DELETE FROM "#{table}"))),
             "App.UserData.delete_all/1 leaves the rows of a removed user in the table #{table}. Delete them there."
    end
  end

  describe "signing up" do
    test "is closed after the first account" do
      assert Accounts.sign_ups_open?()
      owner()
      refute Accounts.sign_ups_open?()
      assert Accounts.sign_up("eve@example.com", @password) == @closed
      # Nor does it tell who has an account.
      assert Accounts.sign_up("ada@example.com", @password) == @closed
      assert [_] = Repo.all(User)
    end

    test "two first accounts at once: the database lets one in" do
      # The second one arrives after the first was told that sign-up is open.
      after_next_query(fn -> {:ok, _} = Accounts.sign_up("fast@example.com", @password) end)
      assert Accounts.sign_up("slow@example.com", @password) == @closed
      assert [%{email: "fast@example.com", role: "owner"}] = Repo.all(User)
    end

    test "can be opened to others, who are not the owner" do
      allow_sign_ups()
      assert %{role: "owner"} = owner()
      assert {:ok, %{role: "member"}} = Accounts.sign_up("bob@example.com", @password)
      assert Accounts.sign_ups_open?()

      assert {:error,
              "There is an account with this email address already. Log in instead, or use another address."} =
               Accounts.sign_up(" BOB@example.com", @password)
    end

    test "wants an email address, and a password of 10 to 200 characters" do
      for email <- ["", "  ", "ada", "a da@example.com", "@example.com"] do
        assert {:error, "Enter a full email address." <> _} = Accounts.sign_up(email, @password)
      end

      for password <- ["", "123456789", String.duplicate("é", 201)] do
        assert {:error, "The password needs 10 to 200 characters" <> _} =
                 Accounts.sign_up("ada@example.com", password)
      end

      allow_sign_ups()
      assert {:ok, _} = Accounts.sign_up("ten@example.com", "1234567890")
      assert {:ok, _} = Accounts.sign_up("long@example.com", String.duplicate("é", 200))
      assert {:ok, _} = Accounts.log_in("long@example.com", String.duplicate("é", 200), nil)
    end

    test "stores no password, and shows neither it nor its hash" do
      owner = owner()
      refute inspect(owner) =~ @password
      refute inspect(owner) =~ "pbkdf2"
      assert Repo.get(User, owner.id).password_hash =~ "$pbkdf2-sha512$"
    end
  end

  describe "logging in" do
    test "takes the address in any case" do
      %{id: id} = owner("Ada@Example.com")
      assert {:ok, %{id: ^id}} = Accounts.log_in(" ADA@example.COM ", @password, nil)
    end

    test "a wrong address and a wrong password get the same answer, for the same work" do
      Application.put_env(:pbkdf2_elixir, :rounds, 20_000)
      on_exit(fn -> Application.put_env(:pbkdf2_elixir, :rounds, 1) end)
      owner()

      work = fn email, password ->
        {:reductions, before} = Process.info(self(), :reductions)
        assert Accounts.log_in(email, password, nil) == @no_match
        {:reductions, later} = Process.info(self(), :reductions)
        later - before
      end

      known = work.("ada@example.com", "wrong password")
      assert_in_delta work.("eve@example.com", "wrong password") / known, 1, 0.2
    end

    test "with a password far too long does not keep the server busy" do
      Application.put_env(:pbkdf2_elixir, :rounds, 20_000)
      on_exit(fn -> Application.put_env(:pbkdf2_elixir, :rounds, 1) end)
      owner()

      time = fn password ->
        elem(:timer.tc(fn -> Accounts.log_in("ada@example.com", password, nil) end), 0)
      end

      # Without a limit it is some 20 times as long.
      assert time.(String.duplicate("x", 9000)) < 5 * time.("wrong password")
    end

    test "when too many others do is put off, and does not count as a failure" do
      owner = owner("patient@example.com")
      for _ <- 1..9, do: Accounts.log_in(owner.email, "wrong password", nil)

      # Strangers have taken every place that they can take.
      for n <- 1..System.schedulers_online(), do: Registry.register(Accounts.Hashing, n, nil)
      assert Accounts.log_in(owner.email, @password, nil) == :busy
      assert Accounts.log_in(owner.email, @password, "eve@example.com") == :busy
      # A browser that has logged in with this address before has a place of its own.
      assert {:ok, _} = Accounts.log_in(owner.email, @password, owner.email)
      for n <- 1..System.schedulers_online(), do: Registry.unregister(Accounts.Hashing, n)

      assert {:ok, _} = Accounts.log_in(owner.email, @password, nil)
    end

    test "is not limited while it works" do
      owner("often@example.com")
      for _ <- 1..12, do: assert({:ok, _} = Accounts.log_in("often@example.com", @password, nil))
    end

    test "is refused after ten failures, whether the address has an account or not" do
      owner("limit@example.com")

      for email <- ["limit@example.com", "nobody@example.com"] do
        for _ <- 1..10, do: assert(Accounts.log_in(email, "wrong password", nil) == @no_match)
        assert {:error, "Too many" <> _} = Accounts.log_in(String.upcase(email), @password, nil)
      end

      # A browser that has logged in with this address before has tries of its own, so a stranger cannot lock it out.
      known = "limit@example.com"
      assert {:ok, _} = Accounts.log_in(known, @password, known)
      assert {:error, "Too many" <> _} = Accounts.log_in(known, @password, "eve@example.com")
    end
  end

  describe "sessions" do
    test "end with a log-out" do
      %{id: id, session_version: version} = owner = owner()
      assert %{id: ^id} = Accounts.user(id, version)
      Accounts.end_sessions(owner)
      assert Accounts.user(id, version) == nil
      assert {:ok, %{session_version: next}} = Accounts.log_in(owner.email, @password, nil)
      assert %{id: ^id} = Accounts.user(id, next)
    end

    test "end with a new password, and the old one is gone" do
      owner = owner("reset@example.com")
      assert {:ok, new} = Accounts.reset_password(" Reset@example.com")
      assert Accounts.user(owner.id, owner.session_version) == nil
      assert Accounts.log_in(owner.email, @password, nil) == @no_match
      assert {:ok, _} = Accounts.log_in(owner.email, new, nil)
      assert {:error, message} = Accounts.reset_password("eve@example.com")
      assert message =~ "eve@example.com"
    end

    test "end with a new password, that works even if the tries were used up" do
      owner = owner("hammered@example.com")
      for _ <- 1..11, do: Accounts.log_in(owner.email, "wrong password", nil)
      {:ok, new} = Accounts.reset_password(owner.email)
      assert {:ok, _} = Accounts.log_in(owner.email, new, nil)
    end

    test "nothing is no session" do
      Accounts.demo()
      assert Accounts.user(nil, nil) == nil
    end
  end
end
