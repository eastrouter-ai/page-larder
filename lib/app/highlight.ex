defmodule App.Highlight do
  @moduledoc """
  A marked passage: the sentences `first` to `last` of one block of a page, as the page counts them.
  """
  use Ecto.Schema
  import Ecto.Query

  alias App.{Changes, Repo, Saved, Sentences}

  @derive {Jason.Encoder, only: ~w(id saved_id block first last quote note at)a}
  schema "highlights" do
    field :owner_id, :integer
    field :saved_id, :integer
    field :block, :integer
    field :first, :integer
    field :last, :integer
    field :quote, :string
    field :note, :string
    # How far in the text it starts, in thousandths.
    field :at, :integer, virtual: true
  end

  def of(owner_id), do: from(h in App.Highlight, where: h.owner_id == ^owner_id)

  def list(owner_id) do
    highlights = Repo.all(from h in of(owner_id), order_by: [h.saved_id, h.block, h.first])
    ids = Enum.map(highlights, & &1.saved_id)

    blocks =
      from(s in Saved.of(owner_id), where: s.id in ^ids, select: {s.id, s.blocks})
      |> Repo.all()
      |> Map.new()

    Enum.map(highlights, &placed(&1, Map.get(blocks, &1.saved_id, [])))
  end

  defp placed(highlight, blocks),
    do: %{highlight | at: Sentences.progress(blocks, highlight.block, highlight.first)}

  @doc "Marks a passage, or changes the remark of one that is marked already."
  @max_note 5000

  def mark(owner_id, %{
        "saved_id" => saved_id,
        "block" => block,
        "first" => first,
        "last" => last,
        "quote" => quote,
        "note" => note
      })
      when is_integer(block) and block >= 0 and is_integer(first) and first >= 0 and
             is_integer(last) and last >= first and is_binary(quote) and is_binary(note) do
    note = String.trim(note)

    with true <- String.length(note) <= @max_note,
         %Saved{} = saved <- Saved.get(owner_id, saved_id),
         true <- within?(Enum.at(saved.blocks, block), quote) do
      old =
        Repo.get_by(App.Highlight,
          owner_id: owner_id,
          saved_id: saved.id,
          block: block,
          first: first,
          last: last
        )

      highlight =
        (old ||
           %App.Highlight{
             owner_id: owner_id,
             saved_id: saved.id,
             block: block,
             first: first,
             last: last
           })
        |> Ecto.Changeset.change(quote: quote, note: note)
        |> Repo.insert_or_update!()

      Changes.tell(owner_id, "highlight:saved", placed(highlight, saved.blocks))
      {:ok, %{id: highlight.id}}
    else
      _ ->
        if String.length(note) > @max_note,
          do:
            {:error,
             "A remark can have up to 5,000 characters. It is not saved yet. Shorten it and save again."},
          else: {:error, "That passage can’t be found. Open the page again and mark it anew."}
    end
  end

  def mark(_owner_id, _), do: {:error, "That passage can’t be marked. Choose it again."}

  def delete(owner_id, id) when is_integer(id) do
    Repo.delete_all(from h in of(owner_id), where: h.id == ^id)
    Changes.tell(owner_id, "highlight:deleted", %{id: id})
  end

  defp within?(nil, _quote), do: false

  defp within?(block, quote),
    do: quote != "" and String.contains?(Enum.map_join(block["spans"], & &1["text"]), quote)
end
