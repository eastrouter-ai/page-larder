defmodule AppWeb.ErrorHTML do
  import Phoenix.Template, only: [embed_templates: 1]

  embed_templates "error_html/*"

  # A form whose token is missing or old.
  def render("403.html", assigns), do: out_of_date(assigns)
  def render("404.html", assigns), do: not_found(assigns)

  # Turns "500.html" into "Internal Server Error", and so on.
  def render(template, _assigns), do: Phoenix.Controller.status_message_from_template(template)
end
