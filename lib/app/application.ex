defmodule App.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      App.Repo,
      {Ecto.Migrator, repos: [App.Repo]},
      {Phoenix.PubSub, name: App.PubSub},
      App.Accounts.LoginLimit,
      {Registry, keys: :unique, name: App.Accounts.Hashing},
      # Before the endpoint, which starts again whenever this does.
      AppWeb.SessionWatch,
      AppWeb.Endpoint
    ]

    # Without SessionWatch nobody would close the open sockets. With this strategy they close with it, and connect again.
    Supervisor.start_link(children, strategy: :rest_for_one, name: App.Supervisor)
  end
end
