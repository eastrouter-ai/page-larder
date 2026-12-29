defmodule AppWeb.SessionHTML do
  import Phoenix.Template, only: [embed_templates: 1]

  embed_templates "session_html/*"

  @doc """
  Why the form was refused: what happened, and the way on. It is there also when there is nothing to say, because the
  fields name it. Screen readers read it out together with the field that has the focus.
  """
  def problem(nil), do: {:safe, ~s(<p id="problem" class="sr" role="status"></p>)}

  def problem(message) do
    [what | how] = String.split(message, ~r/(?<=\.)\s/, parts: 2)

    {:safe,
     [
       ~s(<p id="problem" class="refused" role="status"><strong>),
       escape(what),
       "</strong> ",
       escape(Enum.join(how)),
       "</p>"
     ]}
  end

  defp escape(text), do: Phoenix.HTML.Engine.encode_to_iodata!(text)
end
