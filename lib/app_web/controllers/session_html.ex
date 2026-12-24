defmodule AppWeb.SessionHTML do
  import Phoenix.Template, only: [embed_templates: 1]

  embed_templates "session_html/*"
end
