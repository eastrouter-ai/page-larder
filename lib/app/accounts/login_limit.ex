defmodule App.Accounts.LoginLimit do
  @moduledoc """
  Allows ten failed log-ins for an address in 15 minutes. Kept in memory: a restart forgets them.

  Addresses are counted in a fixed number of buckets, so that made-up ones cannot fill the memory or push others out.
  """
  use Agent

  @tries 10
  @seconds 15 * 60

  def start_link(_) do
    # With the secret, nobody can work out which addresses share a bucket.
    Agent.start_link(fn -> {:crypto.strong_rand_bytes(32), %{}} end, name: __MODULE__)
  end

  @doc """
  Whether there is a try left for `key`. Uses it up, before the password is looked at: otherwise many tries at the
  same moment would all be allowed.
  """
  def take(key, now \\ System.monotonic_time(:second)) do
    Agent.get_and_update(__MODULE__, fn {secret, used} ->
      bucket = bucket(secret, key)

      {allowed, tries} =
        case used do
          %{^bucket => {@tries, until}} when now < until -> {false, {@tries, until}}
          %{^bucket => {n, until}} when now < until -> {true, {n + 1, until}}
          _ -> {true, {1, now + @seconds}}
        end

      {allowed, {secret, Map.put(used, bucket, tries)}}
    end)
  end

  @doc "For a try that did not fail. The failures before it still count."
  def give_back(key) do
    Agent.update(__MODULE__, fn {secret, used} ->
      tries = fn {n, until} -> {max(n - 1, 0), until} end
      {secret, Map.replace_lazy(used, bucket(secret, key), tries)}
    end)
  end

  # One of 65,536.
  defp bucket(secret, key) do
    <<bucket::16, _::binary>> = :crypto.mac(:hmac, :sha256, secret, :erlang.term_to_binary(key))
    bucket
  end
end
