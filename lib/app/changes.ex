defmodule App.Changes do
  @moduledoc "Tells every open page of an owner what changed."

  @doc "The calling process gets `{:changed, event, payload}` for each change from now on. Call it before reading."
  def subscribe(owner_id), do: Phoenix.PubSub.subscribe(App.PubSub, topic(owner_id))

  def tell(owner_id, event, payload) do
    Phoenix.PubSub.broadcast!(App.PubSub, topic(owner_id), {:changed, event, payload})
  end

  defp topic(owner_id), do: "changes:#{owner_id}"
end
