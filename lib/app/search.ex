defmodule App.Search do
  @moduledoc "Finds words in titles and texts, and shows them in their sentences."

  alias App.{Repo, Saved}

  @doc """
  The pages that have every word of the query: how many there are, and the newest 50 of them. A text is a list of parts,
  each with whether it was found.
  """
  def run(owner_id, query) do
    case query |> String.downcase() |> String.split() |> Enum.uniq() do
      [] ->
        %{total: 0, results: []}

      words ->
        {:ok, pattern} = words |> Enum.map_join("|", &Regex.escape/1) |> Regex.compile("iu")

        found =
          Saved.of(owner_id)
          |> Repo.all()
          |> Enum.sort_by(& &1.id, :desc)
          |> Enum.filter(&has_all?(&1, words))

        results =
          found
          |> Enum.take(50)
          |> Enum.map(fn saved ->
            %{
              id: saved.id,
              title: parts(saved.title, pattern),
              sentences: sentences(saved, pattern)
            }
          end)

        %{total: length(found), results: results}
    end
  end

  defp has_all?(saved, words) do
    text = String.downcase(saved.title <> "\n" <> App.Readable.plain(saved.blocks))
    Enum.all?(words, &String.contains?(text, &1))
  end

  defp sentences(saved, pattern) do
    saved.blocks
    |> Stream.with_index()
    |> Stream.flat_map(fn {block, index} ->
      block["spans"]
      |> Enum.map_join(& &1["text"])
      |> String.split(~r/(?<=[.!?…])\s+|\n/u, trim: true)
      |> Enum.filter(&Regex.match?(pattern, &1))
      |> Enum.map(&%{block: index, parts: parts(shorten(&1, pattern), pattern)})
    end)
    |> Enum.take(3)
  end

  # A very long sentence is cut to what is around the first word found.
  defp shorten(sentence, pattern) do
    if String.length(sentence) <= 240 do
      sentence
    else
      [{at, _}] = Regex.run(pattern, sentence, return: :index, capture: :first)
      before = sentence |> binary_part(0, at) |> String.length()
      start = max(before - 100, 0)
      "…" <> String.slice(sentence, start, 240) <> "…"
    end
  end

  defp parts(text, pattern) do
    pattern
    |> Regex.split(text, include_captures: true)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&%{text: &1, found: Regex.match?(pattern, &1)})
  end
end
