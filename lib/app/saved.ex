defmodule App.Saved do
  @moduledoc "A saved page or pasted text."
  use Ecto.Schema
  import Ecto.Query

  alias App.{Changes, Highlight, Readable, Repo, Sentences}

  @max_text 500_000

  @derive {Jason.Encoder,
           only:
             ~w(id url title site published words progress read favourite archived tags saved_on
                place_block place_sentence around opened_at)a}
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

    # The sentence where the reader stopped: its block, and its number in the block. `progress` is how far that is.
    field :place_block, :integer
    field :place_sentence, :integer
    # The words of that sentence and around it, for the library. See `App.Sentences.around/3`.
    field :around, :map

    # When the page was last opened to read on. The library shows the place of the latest one large.
    field :opened_at, :utc_datetime_usec
    timestamps()
  end

  def of(owner_id), do: from(s in App.Saved, where: s.owner_id == ^owner_id)

  @doc "Without the text, which can be long."
  def list(owner_id) do
    fields = ~w(id url title site published words progress read favourite archived tags
                inserted_at place_block place_sentence around opened_at)a

    from(s in of(owner_id), order_by: s.id, select: struct(s, ^fields))
    |> Repo.all()
    |> Enum.map(&(&1 |> first_words(owner_id) |> dated()))
  end

  # A page from before that was never started gets its first sentence here, once. One with a percentage gets the
  # sentence at that place from the page, when it is opened.
  defp first_words(%{around: nil, progress: 0} = saved, owner_id) do
    mine = from s in of(owner_id), where: s.id == ^saved.id
    around = Sentences.around(Repo.one!(from s in mine, select: s.blocks), 0, 0)
    Repo.update_all(mine, set: [around: around])
    %{saved | around: around}
  end

  defp first_words(saved, _owner_id), do: saved

  defp dated(saved),
    do: %{saved | saved_on: Date.to_iso8601(NaiveDateTime.to_date(saved.inserted_at))}

  def get(owner_id, id) when is_integer(id),
    do: Repo.get_by(App.Saved, id: id, owner_id: owner_id)

  def get(_owner_id, _id), do: nil

  def missing_address,
    do: "The address is missing. Paste the address of a page into the field."

  @doc "Saves the page at an address. One that is saved already is not fetched again."
  def read(owner_id, address) do
    address = address |> String.trim() |> with_scheme()

    cond do
      address == "" ->
        {:error, missing_address()}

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
        {:error, "The title is missing. Give the text a name, so that you can find it again."}

      String.length(text) > @max_text ->
        {:error, "The text is too long. Split it and save it in parts."}

      true ->
        case blocks(text) do
          [] ->
            {:error, "The text is missing. Paste it into the large field."}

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

  def flag(_owner_id, _id, _flag, _value),
    do: {:error, "That can’t be changed. Open the page again and try once more."}

  @doc "Keeps the place: how far it is, and the sentence there if the page names one that the text has."
  def progress(owner_id, id, progress, block \\ nil, number \\ nil) when is_integer(progress) do
    progress = progress |> max(0) |> min(1000)

    with %{} = saved <- get(owner_id, id),
         %{} = around <- Sentences.around(saved.blocks, block, number) do
      change(owner_id, id,
        progress: progress,
        place_block: block,
        place_sentence: number,
        around: around
      )
    else
      _ ->
        place = [progress: progress, place_block: nil, place_sentence: nil]

        # A finished page keeps the words it had: an open library may still show it large. Elsewhere a percentage
        # alone says nothing of a sentence.
        words =
          case progress do
            1000 -> []
            0 -> [around: first_sentence(owner_id, id)]
            _ -> [around: nil]
          end

        change(owner_id, id, place ++ words)
    end
  end

  defp first_sentence(owner_id, id) do
    if saved = get(owner_id, id), do: Sentences.around(saved.blocks, 0, 0)
  end

  @doc "Notes that the page is being read, so that the library can show its place."
  def opened(owner_id, id), do: change(owner_id, id, opened_at: DateTime.utc_now())

  def tag(owner_id, id, tags) do
    tags =
      tags
      |> String.split(",")
      |> Enum.map(&(&1 |> String.split() |> Enum.join(" ") |> String.downcase()))
      |> Enum.reject(&(&1 == ""))
      |> Enum.uniq()

    cond do
      Enum.any?(tags, &(String.length(&1) > 40)) ->
        {:error,
         "A tag can have up to 40 characters. Your tags were not saved. Shorten the long one and save again."}

      length(tags) > 20 ->
        {:error,
         "A page can have up to 20 tags. Your tags were not saved. Remove some and save again."}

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

  def gone, do: "This page is gone. It was deleted, perhaps in another window."

  defp change(owner_id, id, changes) do
    case get(owner_id, id) do
      nil ->
        {:error, gone()}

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
    {:ok, %{id: saved.id, again: true, archived: saved.archived}}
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
        words: words,
        around: Sentences.around(page.blocks, 0, 0)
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
