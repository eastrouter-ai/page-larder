defmodule AppWeb.PageControllerTest do
  use AppWeb.ChannelCase

  import Phoenix.ConnTest, except: [connect: 2, connect: 3]

  test "the page has a place for Elm and names the channel to join" do
    page = build_conn() |> get("/") |> html_response(200)
    assert page =~ ~s(id="elm")
    assert page =~ ~s(data-topic="page:#{App.Accounts.demo().id}")
  end

  test "an address that leads nowhere gets a page of its own" do
    page = build_conn() |> get("/no/such/page") |> html_response(404)
    assert page =~ "There is nothing at this address."
  end
end
