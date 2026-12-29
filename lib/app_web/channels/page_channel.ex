defmodule AppWeb.PageChannel do
  use Phoenix.Channel

  alias App.{Changes, Highlight, Prefs, Saved}

  @impl true
  def join("page:" <> owner, _params, socket) do
    owner_id = socket.assigns.owner_id

    if owner == to_string(owner_id) do
      # Before reading: a change made while the page is read is then sent afterwards, not missed.
      Changes.subscribe(owner_id)
      {:ok, page(owner_id), socket}
    else
      {:error, %{message: "Not found."}}
    end
  end

  defp owner(socket), do: socket.assigns.owner_id

  defp page(owner_id),
    do: %{
      pages: Saved.list(owner_id),
      highlights: Highlight.list(owner_id),
      prefs: Prefs.get(owner_id)
    }

  @impl true
  # From Changes.tell: reaches every open tab of this owner, the one that asked too.
  def handle_info({:changed, event, payload}, socket) do
    push(socket, event, payload)
    {:noreply, socket}
  end

  # What `handle_in` returns. The result is `:ok`, `{:ok, fields}` or `{:error, message}`, with a message for the user.
  defp respond(result, socket) do
    case result do
      :ok -> {:reply, {:ok, %{}}, socket}
      {:ok, fields} -> {:reply, {:ok, fields}, socket}
      {:error, message} -> {:reply, {:error, %{message: message}}, socket}
    end
  end

  @impl true
  def handle_in("page:save", %{"address" => address}, socket) when is_binary(address) do
    case Saved.read(owner(socket), address) do
      {:error, message} ->
        # Pasting is no way out for an address that is wrong or missing.
        paste = message not in [App.Fetch.wrong_address(), Saved.missing_address()]
        {:reply, {:error, %{message: message, paste: paste}}, socket}

      saved ->
        respond(saved, socket)
    end
  end

  def handle_in("page:paste", %{"title" => title, "text" => text}, socket)
      when is_binary(title) and is_binary(text),
      do: respond(Saved.paste(owner(socket), title, text), socket)

  def handle_in("page:open", %{"id" => id} = payload, socket) do
    case Saved.get(owner(socket), id) do
      nil ->
        respond({:error, Saved.gone()}, socket)

      saved ->
        # A look at a found sentence or a highlight is not reading on.
        if payload["jump"] != true, do: Saved.opened(owner(socket), saved.id)
        respond({:ok, %{id: saved.id, blocks: saved.blocks}}, socket)
    end
  end

  def handle_in("page:flag", %{"id" => id, "flag" => flag, "value" => value}, socket),
    do: respond(Saved.flag(owner(socket), id, flag, value), socket)

  # Read on from a passage that was jumped to: opening it there was not reading yet.
  def handle_in("page:read", %{"id" => id}, socket),
    do: respond(Saved.opened(owner(socket), id), socket)

  def handle_in("page:progress", %{"id" => id, "progress" => progress} = payload, socket)
      when is_integer(progress) do
    %{"block" => block, "sentence" => sentence} =
      Map.merge(%{"block" => nil, "sentence" => nil}, payload)

    respond(Saved.progress(owner(socket), id, progress, block, sentence), socket)
  end

  def handle_in("page:tags", %{"id" => id, "tags" => tags}, socket) when is_binary(tags),
    do: respond(Saved.tag(owner(socket), id, tags), socket)

  def handle_in("page:delete", %{"id" => id}, socket),
    do: respond(Saved.delete(owner(socket), id), socket)

  def handle_in("highlight:save", payload, socket),
    do: respond(Highlight.mark(owner(socket), payload), socket)

  def handle_in("highlight:delete", %{"id" => id}, socket) when is_integer(id),
    do: respond(Highlight.delete(owner(socket), id), socket)

  def handle_in("prefs:set", %{"size" => size, "width" => width}, socket),
    do: respond(Prefs.set(owner(socket), size, width), socket)

  def handle_in("search", %{"query" => query}, socket) when is_binary(query) do
    if String.length(query) > 500,
      do: respond({:error, "That is more than 500 characters. A few words are enough."}, socket),
      else: respond({:ok, App.Search.run(owner(socket), query)}, socket)
  end

  def handle_in("export", _payload, socket),
    do: respond({:ok, %{text: App.Export.markdown(owner(socket))}}, socket)

  # Keep this last. Without it, an event nobody handles would end the channel, and the page would
  # say that the connection is lost.
  def handle_in(event, _payload, socket) do
    respond({:error, "The server can’t do “#{event}”. Load the page again."}, socket)
  end
end
