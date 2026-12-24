defmodule AppWeb.PageControllerTest do
  use AppWeb.ChannelCase

  import Phoenix.ConnTest, except: [connect: 2, connect: 3]

  test "the page has a place for Elm and names the channel to join" do
    page = build_conn() |> get("/") |> html_response(200)
    assert page =~ ~s(id="elm")
    assert page =~ ~s(data-topic="page:#{App.Accounts.demo().id}")
  end
end
