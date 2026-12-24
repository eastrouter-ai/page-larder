defmodule AppWeb.UserSocketTest do
  use AppWeb.ChannelCase

  import Phoenix.ConnTest, except: [connect: 2, connect: 3]
  import Plug.Conn

  @endpoint AppWeb.Endpoint

  defp connect_from(origin) do
    build_conn()
    |> Map.update!(:req_headers, &[{"host", "localhost"} | &1])
    |> put_req_header("origin", origin)
    |> put_req_header("connection", "upgrade")
    |> put_req_header("upgrade", "websocket")
    |> put_req_header("sec-websocket-key", Base.encode64("sixteen bytes ok"))
    |> put_req_header("sec-websocket-version", "13")
    |> put_req_header("sec-websocket-protocol", "phoenix, base64url.bearer.phx.#{token()}")
    |> get("/socket/websocket?vsn=2.0.0")
  end

  defp token do
    App.Accounts.demo() |> AppWeb.UserSocket.token() |> Base.encode64(padding: false)
  end

  test "takes connections from the app's own page, whatever its port" do
    assert connect_from("http://localhost:4000").state == :upgraded
    assert connect_from("http://127.0.0.1:8080").state == :upgraded
  end

  @tag :capture_log
  test "refuses another website open in the same browser" do
    assert connect_from("https://evil.example").status == 403
    assert connect_from("http://localhost.evil.example").status == 403
  end
end
