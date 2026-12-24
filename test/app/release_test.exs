defmodule App.ReleaseTest do
  use AppWeb.ChannelCase

  import ExUnit.CaptureIO

  # Not ExUnit's :tmp_dir, which would leave the secrets in the project's folder.
  setup do
    name = "app-test-#{System.pid()}-#{System.unique_integer([:positive])}"
    dir = Path.join(System.tmp_dir!(), name)
    File.mkdir!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    %{dir: dir}
  end

  test "makes a secret once, that only the app can read", %{dir: dir} do
    secret = App.Release.secret(dir)
    assert byte_size(secret) >= 64
    assert App.Release.secret(dir) == secret
    assert Bitwise.band(File.stat!(Path.join(dir, "secret")).mode, 0o777) == 0o600
  end

  test "each installation has its own", %{dir: dir} do
    other = Path.join(dir, "other")
    File.mkdir!(other)
    refute App.Release.secret(other) == App.Release.secret(dir)
  end

  test "reset_password prints a new password, or what is wrong" do
    {:ok, _} = App.Accounts.sign_up("ada@example.com", "correct horse battery")

    "New password: " <> password =
      capture_io(fn -> App.Release.reset_password("ada@example.com") end)

    assert {:ok, _} = App.Accounts.log_in("ada@example.com", String.trim(password), nil)

    assert capture_io(:stderr, fn ->
             assert catch_exit(App.Release.reset_password("eve@example.com")) == {:shutdown, 1}
           end) =~ "eve@example.com"
  end
end
