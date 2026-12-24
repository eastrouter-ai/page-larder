defmodule AppWeb.SessionWatch do
  @moduledoc """
  Closes the sockets of sessions that have ended. It looks every few seconds, because `reset_password` runs outside
  the app and can only change the database. `close/1` is for what cannot wait.
  """
  use GenServer

  require Logger

  alias App.Accounts

  @every 5_000

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc "A socket of this session is being opened. `{user_id, session_version}`"
  def opened(session), do: GenServer.cast(__MODULE__, {:opened, session})

  @doc "Closes the sockets of a session: that of a user as it was, or `{user_id, session_version}`."
  def close(%Accounts.User{id: id, session_version: version}), do: close({id, version})
  def close(session), do: AppWeb.Endpoint.broadcast(socket_id(session), "disconnect", %{})

  @doc "The id of the sockets of a session. A \"disconnect\" on this topic closes them."
  def socket_id({user_id, version}), do: "session:#{user_id}:#{version}"

  @impl true
  def init(_) do
    # The tests say when.
    unless Application.get_env(:app, :session_watch_by_hand),
      do: :timer.send_interval(@every, :tick)

    {:ok, %{open: MapSet.new(), ended: MapSet.new()}}
  end

  @impl true
  def handle_cast({:opened, session}, state) do
    {:noreply, %{state | open: MapSet.put(state.open, session)}}
  end

  @impl true
  def handle_info(:tick, state) do
    {:noreply, if(Enum.empty?(state.open), do: state, else: look(state))}
  rescue
    # The database is busy. Forget nothing and look again at the next tick.
    error ->
      Logger.error("Sessions could not be looked at: #{Exception.message(error)}")
      {:noreply, state}
  end

  # A socket that was just opening may have missed the message, so an ended session is forgotten one tick later.
  defp look(%{open: open, ended: before}) do
    ended = Accounts.ended(open)
    Enum.each(ended, &close/1)
    unless Enum.empty?(before), do: Accounts.remove_leftovers(before)
    %{open: MapSet.difference(open, before), ended: ended}
  end
end
