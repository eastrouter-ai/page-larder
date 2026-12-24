defmodule AppWeb.Router do
  use Phoenix.Router

  import Phoenix.Controller

  pipeline :browser do
    plug :accepts, ["html"]
    plug :put_secure_browser_headers
    plug :fetch_session
    plug :protect_from_forgery
    plug AppWeb.CurrentUser
  end

  scope "/", AppWeb do
    pipe_through :browser

    get "/", PageController, :home

    get "/sign-up", SessionController, :sign_up_form
    post "/sign-up", SessionController, :sign_up
    get "/log-in", SessionController, :log_in_form
    post "/log-in", SessionController, :log_in
    post "/log-out", SessionController, :log_out
    get "/socket-token", SessionController, :socket_token
  end
end
