defmodule App.Accounts.LoginLimitTest do
  use ExUnit.Case, async: true

  alias App.Accounts.LoginLimit

  defp key, do: "limit#{System.unique_integer()}@example.com"

  test "ten tries that fail within 15 minutes, then no more until they are over" do
    key = key()
    for second <- 1..10, do: assert(LoginLimit.take(key, second))
    refute LoginLimit.take(key, 11)
    refute LoginLimit.take(key, 1 + 15 * 60 - 1)

    assert LoginLimit.take(key, 1 + 15 * 60)
  end

  test "a try that worked does not count, and does not forgive the others" do
    key = key()
    for _ <- 1..9, do: LoginLimit.take(key, 0)
    assert LoginLimit.take(key, 0)
    LoginLimit.give_back(key)
    assert LoginLimit.take(key, 0)
    refute LoginLimit.take(key, 0)
  end

  test "addresses do not share a limit" do
    key = key()
    for _ <- 1..11, do: LoginLimit.take(key, 0)
    refute LoginLimit.take(key, 0)
    assert LoginLimit.take(key(), 0)
  end

  test "an address cannot be made up to use up the tries of another" do
    key = key()
    # With a hash that is the same everywhere, this is how a stranger would look for one.
    bucket = :erlang.phash2(key, 65_536)
    collision = Enum.find(Stream.iterate(0, &(&1 + 1)), &(:erlang.phash2(&1, 65_536) == bucket))

    for _ <- 1..11, do: LoginLimit.take(collision, 0)
    assert LoginLimit.take(key, 0)
  end

  test "tries at the same moment are counted too" do
    key = key()
    tries = Task.await_many(for _ <- 1..50, do: Task.async(fn -> LoginLimit.take(key, 0) end))
    assert Enum.count(tries, & &1) == 10
  end
end
