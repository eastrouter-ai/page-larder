defmodule App.Saved do
  @moduledoc "A saved page or pasted text."
  use Ecto.Schema
  import Ecto.Query

  alias App.{Changes, Highlight, Readable, Repo}

  @max_text 500_000

  @derive {Jason.Encoder,
           only:
             ~w(id url title site published words progress read favourite archived tags saved_on)a}
  schema "saved" do
    field :owner_id, :integer
    field :url, :string
    field :title, :string
    field :site, :string
    field :published, :string
    field :blocks, {:array, :map}
    field :words, :integer
    field :progress, :integer, default: 0
    field :read, :boolean, default: false
    field :favourite, :boolean, default: false
    field :archived, :boolean, default: false
    field :tags, {:array, :string}, default: []
    field :saved_on, :string, virtual: true
    timestamps()
  end

  def of(owner_id), do: from(s in App.Saved, where: s.owner_id == ^owner_id)

  @doc "Without the text, which can be long."
  def list(owner_id) do
    fields = ~w(id url title site published words progress read favourite archived tags
                inserted_at)a

    from(s in of(owner_id), order_by: s.id, select: struct(s, ^fields))
    |> Repo.all()
    |> Enum.map(&dated/1)
  end

  defp dated(saved),
    do: %{saved | saved_on: Date.to_iso8601(NaiveDateTime.to_date(saved.inserted_at))}

  def get(owner_id, id) when is_integer(id),
    do: Repo.get_by(App.Saved, id: id, owner_id: owner_id)

  def get(_owner_id, _id), do: nil

  @doc "Saves the page at an address. One that is saved already is not fetched again."
  def read(owner_id, address) do
    address = address |> String.trim() |> with_scheme()

    cond do
      address == "" ->
        {:error, "Type the address of a page."}

      saved = by_url(owner_id, address) ->
        again(saved)

      true ->
        with {:ok, page} <- Readable.open(address) do
          if saved = by_url(owner_id, page.url),
            do: again(saved),
            else: insert(owner_id, page)
        end
    end
  end

  @doc "Saves a pasted text."
  def paste(owner_id, title, text) do
    title = String.slice(String.trim(title), 0, 300)

    cond do
      title == "" ->
        {:error, "Give the text a title."}

      String.length(text) > @max_text ->
        {:error, "That text is too long."}

      true ->
        case blocks(text) do
          [] ->
            {:error, "Paste the text to save."}

          blocks ->
            same =
              Repo.all(from s in of(owner_id), where: s.url == "" and s.title == ^title)
              |> Enum.find(&(&1.blocks == blocks))

            if same,
              do: again(same),
              else:
                insert(owner_id, %{
                  url: "",
                  title: title,
                  site: "Pasted text",
                  published: "",
                  blocks: blocks
                })
        end
    end
  end

  def flag(owner_id, id, flag, value)
      when flag in ~w(read favourite archived) and is_boolean(value),
      do: change(owner_id, id, [{String.to_existing_atom(flag), value}])

  def flag(_owner_id, _id, _flag, _value), do: {:error, "That can't be changed."}

  def progress(owner_id, id, progress) when is_integer(progress),
    do: change(owner_id, id, progress: progress |> max(0) |> min(1000))

  def tag(owner_id, id, tags) do
    tags =
      tags
      |> String.split(",")
      |> Enum.map(&(&1 |> String.split() |> Enum.join(" ") |> String.downcase()))
      |> Enum.reject(&(&1 == ""))
      |> Enum.uniq()

    cond do
      Enum.any?(tags, &(String.length(&1) > 40)) ->
        {:error, "A tag can have 40 characters. Shorten the long one."}

      length(tags) > 20 ->
        {:error, "A page can have 20 tags."}

      true ->
        change(owner_id, id, tags: tags)
    end
  end

  def delete(owner_id, id) do
    if saved = get(owner_id, id) do
      Repo.delete_all(from h in Highlight.of(owner_id), where: h.saved_id == ^saved.id)
      Repo.delete_all(from s in of(owner_id), where: s.id == ^saved.id)
      Changes.tell(owner_id, "page:deleted", %{id: saved.id})
    end

    :ok
  end

  defp change(owner_id, id, changes) do
    case get(owner_id, id) do
      nil ->
        {:error, "That page is gone."}

      saved ->
        saved = saved |> Ecto.Changeset.change(changes) |> Repo.update!()
        Changes.tell(owner_id, "page:saved", dated(saved))
        :ok
    end
  end

  defp with_scheme(""), do: ""

  defp with_scheme(address),
    do: if(String.contains?(address, "://"), do: address, else: "https://" <> address)

  defp by_url(owner_id, url),
    do: Repo.one(from s in of(owner_id), where: s.url == ^url, limit: 1)

  defp again(saved) do
    :ok = change(saved.owner_id, saved.id, archived: false)
    {:ok, %{id: saved.id}}
  end

  defp insert(owner_id, page) do
    words = page.blocks |> Readable.plain() |> String.split() |> length()

    saved =
      Repo.insert!(%App.Saved{
        owner_id: owner_id,
        url: page.url,
        title: page.title,
        site: page.site,
        published: page.published,
        blocks: page.blocks,
        words: words
      })

    Changes.tell(owner_id, "page:saved", dated(saved))
    {:ok, %{id: saved.id}}
  end

  # Paragraphs are divided by empty lines. "# " starts a heading, "- " an item and "> " a quote.
  defp blocks(text) do
    text
    |> String.replace("\r\n", "\n")
    |> String.split(~r/\n[ \t]*\n/)
    |> Enum.flat_map(fn chunk ->
      chunk
      |> String.split("\n", trim: true)
      |> Enum.map(&line/1)
      |> Enum.reject(fn {_, text} -> text == "" end)
      |> Enum.chunk_while([], &join/2, fn
        [] -> {:cont, []}
        open -> {:cont, close(open), []}
      end)
    end)
  end

  defp line(line) do
    case String.trim(line) do
      "# " <> rest -> {"h", String.trim(rest)}
      "## " <> rest -> {"h", String.trim(rest)}
      "- " <> rest -> {"li", String.trim(rest)}
      "* " <> rest -> {"li", String.trim(rest)}
      "> " <> rest -> {"quote", String.trim(rest)}
      rest -> {"p", rest}
    end
  end

  # Lines of one paragraph or quote belong together; headings and items stand alone.
  defp join({kind, text}, [{kind, _} | _] = open) when kind in ["p", "quote"],
    do: {:cont, [{kind, text} | open]}

  defp join(line, []), do: {:cont, [line]}
  defp join(line, open), do: {:cont, close(open), [line]}

  defp close([{kind, _} | _] = lines) do
    text = lines |> Enum.reverse() |> Enum.map_join(" ", &elem(&1, 1))
    %{"kind" => kind, "spans" => [%{"text" => text, "href" => ""}]}
  end
end
