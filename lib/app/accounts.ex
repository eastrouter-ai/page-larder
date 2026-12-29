defmodule App.Accounts do
  @moduledoc """
  Who uses the app. What a user makes is stored with the user's id as `owner_id`.

  The first account is the owner's. Before there is one, and while no AI model is set up, every visitor is the demo
  user: a user like any other, except that nobody can log in as it.
  """
  import Ecto.Query

  alias App.Accounts.{LoginLimit, User}
  alias App.{Repo, UserData}

  @closed "Sign-up is closed. Only the owner of this page-larder can give out accounts."

  @doc "The demo user, or nil once there is an account or a model."
  def demo do
    if demo_on?() do
      with nil <- Repo.get_by(User, role: "demo") do
        Repo.insert!(%User{role: "demo"}, on_conflict: :nothing)
        Repo.get_by(User, role: "demo")
      end
    end
  end

  defp demo_on?, do: not owner?()

  @doc "Whether somebody has made an account."
  def owner?, do: Repo.exists?(from u in User, where: u.role == "owner")

  @doc "The user of a session, or nil when the session has ended."
  def user(nil, _version), do: nil

  def user(id, version) do
    case Repo.get_by(User, id: id, session_version: version) do
      %User{role: "demo"} = demo -> if demo_on?(), do: demo
      user -> user
    end
  end

  def sign_ups_open? do
    Application.fetch_env!(:app, __MODULE__)[:allow_sign_ups] or not owner?()
  end

  @doc """
  Makes an account: `{:ok, user}`, `{:error, message}` with a message for the visitor, or `:busy`.
  """
  def sign_up(email, password) do
    new = User.changeset(%User{}, %{email: email, password: password})

    cond do
      not sign_ups_open?() -> {:error, @closed}
      not new.valid? -> {:error, message(new)}
      true -> hash_and_insert(new)
    end
  end

  defp hash_and_insert(new) do
    with %{} = hashed <- hashing(places(), fn -> hash_password(new) end), do: insert(hashed)
  end

  # Somebody else may have become the owner since sign_ups_open?() was asked. The database knows: it takes one owner.
  defp insert(new) do
    with {:error, _} <- insert_owner(new) do
      if sign_ups_open?() do
        with {:error, member} <- Repo.insert(new), do: {:error, message(member)}
      else
        {:error, @closed}
      end
    end
  end

  defp insert_owner(new) do
    Repo.transact(fn ->
      with {:ok, owner} <- Repo.insert(Ecto.Changeset.put_change(new, :role, "owner")) do
        for demo <- Repo.all(from u in User, where: u.role == "demo") do
          UserData.delete_all(demo.id)
          Repo.delete!(demo)
        end

        {:ok, owner}
      end
    end)
  end

  defp hash_password(changeset) do
    hash = Pbkdf2.hash_pwd_salt(Ecto.Changeset.get_change(changeset, :password))

    changeset
    |> Ecto.Changeset.delete_change(:password)
    |> Ecto.Changeset.put_change(:password_hash, hash)
  end

  # A hash keeps a processor busy for a good part of a second, so only as many run at once as there are places: one for
  # every two processors, or one, and one more for a browser that has logged in with the address before. At low priority
  # they get fewer turns than everything else. A place is a name in the registry, which lets go of it if the process dies.
  defp places, do: Enum.to_list(1..max(1, div(System.schedulers_online(), 2)))

  defp hashing(places, fun, waits \\ 40) do
    place = Enum.find(places, &match?({:ok, _}, Registry.register(__MODULE__.Hashing, &1, nil)))

    cond do
      place ->
        priority = Process.flag(:priority, :low)

        try do
          fun.()
        after
          Process.flag(:priority, priority)
          Registry.unregister(__MODULE__.Hashing, place)
        end

      waits > 0 ->
        Process.sleep(50)
        hashing(places, fun, waits - 1)

      true ->
        :busy
    end
  end

  defp message(%{errors: errors}) do
    # The first field that is wrong.
    {_field, {message, _}} = List.last(errors)
    message
  end

  @doc """
  `{:ok, user}`, `:busy`, or `{:error, message}` with a message that does not tell whether the address has an account.

  `known_email` is the address this browser has logged in with before. It gets tries and a place of its own, so a
  stranger who uses up the others does not lock the owner out.
  """
  def log_in(email, password, known_email) do
    email = User.normal_email(email)
    user = Repo.get_by(User, email: email)
    # With the version, because a new password from reset_password/1 must work at once.
    known = email == known_email
    key = {email, known, user && user.session_version}
    places = if known, do: [:known | places()], else: places()

    if LoginLimit.take(key) do
      case hashing(places, fn -> right_password?(user, password) end) do
        false ->
          {:error, "Email address and password don’t belong together. Check both and try again."}

        right_or_busy ->
          LoginLimit.give_back(key)
          if right_or_busy == true, do: {:ok, user}, else: :busy
      end
    else
      {:error, "Too many tries with this address. Wait 15 minutes, then try again."}
    end
  end

  # More bytes than 200 characters can have would make the hash slow.
  defp right_password?(%User{password_hash: hash}, password) when byte_size(password) <= 800 do
    Pbkdf2.verify_pass(password, hash)
  end

  # The same work, so that the time does not tell either.
  defp right_password?(_, _), do: Pbkdf2.no_user_verify()

  @doc "Ends the user's sessions in every browser. `AppWeb.SessionWatch` closes the sockets that are open."
  def end_sessions(%User{id: id}) do
    Repo.update_all(from(u in User, where: u.id == ^id), inc: [session_version: 1])
    :ok
  end

  @doc "Gives an account a new random password and ends its sessions. See `App.Release.reset_password/1`."
  def reset_password(email) do
    email = User.normal_email(email)
    password = Base.url_encode64(:crypto.strong_rand_bytes(12))
    account = from u in User, where: u.email == ^email

    case Repo.update_all(account,
           set: [password_hash: Pbkdf2.hash_pwd_salt(password)],
           inc: [session_version: 1]
         ) do
      {1, _} -> {:ok, password}
      {0, _} -> {:error, "There is no account with the email address #{email}."}
    end
  end

  @doc "Of these `{user_id, session_version}`, the ones that have ended."
  def ended(sessions) do
    ids = Enum.map(sessions, fn {id, _version} -> id end)
    open = Repo.all(from u in User, where: u.id in ^ids, select: {u.id, u.session_version})
    MapSet.difference(sessions, MapSet.new(open))
  end

  @doc "For users that are gone: deletes what their pages still sent while the sockets were being closed."
  def remove_leftovers(sessions) do
    ids = Enum.map(sessions, fn {id, _version} -> id end)
    there = Repo.all(from u in User, where: u.id in ^ids, select: u.id)
    Enum.each(ids -- there, &UserData.delete_all/1)
  end
end
