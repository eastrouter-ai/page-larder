defmodule AppWeb.ErrorHTML do
  # A form whose token is missing or old.
  def render("403.html", _assigns) do
    {:safe,
     ~s(<!DOCTYPE html><html lang="en"><title>Out of date</title><p>This page was out of date, so nothing was done. ) <>
       ~s(<a href="/">Open the app again</a> and repeat it. If this keeps happening, your browser does not keep ) <>
       ~s(the app's cookie.</p></html>)}
  end

  # Turns "404.html" into "Not Found", and so on.
  def render(template, _assigns), do: Phoenix.Controller.status_message_from_template(template)
end
