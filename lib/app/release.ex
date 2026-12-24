defmodule App.Release do
  @moduledoc "Work on the data folder that happens outside the running app."

  @doc """
  Prints a new random password for an account and logs it out everywhere. On the command line:

      docker compose exec app bin/app eval 'App.Release.reset_password("you@example.com")'
  """
  def reset_password(email) do
    {:ok, result, _apps} =
      Ecto.Migrator.with_repo(App.Repo, fn _repo -> App.Accounts.reset_password(email) end)

    case result do
      {:ok, password} ->
        IO.puts("New password: #{password}")

      {:error, message} ->
        IO.puts(:stderr, message)
        exit({:shutdown, 1})
    end
  end

  @doc "The secret this installation signs with. Made at the first start and kept in the data folder."
  def secret(dir) do
    path = Path.join(dir, "secret")

    case File.read(path) do
      {:ok, secret} -> secret
      {:error, :enoent} -> make_secret(path)
    end
  end

  # Written under another name first, so a crash cannot leave an empty or readable secret behind.
  defp make_secret(path) do
    secret = Base.encode64(:crypto.strong_rand_bytes(48))
    new = path <> ".new"
    File.write!(new, "")
    File.chmod!(new, 0o600)
    File.write!(new, secret)
    File.rename!(new, path)
    secret
  end
end
