defmodule AppWeb.ChannelCase do
  @moduledoc """
  For tests of channels and the database: each test's changes are undone at its end.
  SQLite has one writer at a time, so these tests take turns: `async: true` is refused.
  """
  use ExUnit.CaseTemplate

  using do
    quote do
      import Phoenix.ChannelTest
      import AppWeb.ChannelCase, only: [owner_id: 0]
      @endpoint AppWeb.Endpoint
    end
  end

  setup tags do
    if tags.async, do: raise("remove `async: true`: tests with a database take turns")
    owner = Ecto.Adapters.SQL.Sandbox.start_owner!(App.Repo, shared: true)
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
    # The next test uses the same ids again, which the app never does.
    on_exit(fn ->
      :sys.replace_state(AppWeb.SessionWatch, fn _ ->
        %{open: MapSet.new(), ended: MapSet.new()}
      end)
    end)
  end

  @doc "The id of a new user, for `owner_id`."
  def owner_id do
    email = "user#{System.unique_integer([:positive])}@example.com"
    App.Repo.insert!(%App.Accounts.User{email: email}).id
  end
end
