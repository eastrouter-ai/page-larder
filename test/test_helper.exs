# The default of 100 ms is short for a busy computer.
ExUnit.start(assert_receive_timeout: 2000)
Ecto.Adapters.SQL.Sandbox.mode(App.Repo, :manual)
