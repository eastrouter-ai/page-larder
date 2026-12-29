defmodule App.Search do
  @moduledoc "Finds words in titles and texts, and shows them in their sentences."

  alias App.{Repo, Saved, Sentences}

  # How many found sentences a page shows. The rest is counted.
  @shown 5
  @longest 240

  @doc """
  The pages that have every word of the query: how many there are, and the newest 50 of them, each with its first found
  sentences and how many more there are. A text is a list of parts, each with whether it was found. ' and ’ are the same
  letter, and so are " and “ ”.
  """
  def run(owner_id, query) do
    case query |> fold() |> String.split() |> Enum.uniq() do
      [] ->
        %{total: 0, results: []}

      words ->
        {:ok, pattern} = words |> Enum.map_join("|", &loose/1) |> Regex.compile("iu")

        found =
          Saved.of(owner_id)
          |> Repo.all()
          |> Enum.sort_by(& &1.id, :desc)
          |> Enum.filter(&has_all?(&1, words))

        results =
          found
          |> Enum.take(50)
          |> Enum.map(fn saved ->
            # The sentences with every word come first; among equals the order of the text stays.
            {shown, rest} =
              saved
              |> matches(pattern)
              |> Enum.sort_by(fn {_, _, sentence, _} -> not contains_all?(sentence, words) end)
              |> Enum.split(@shown)

            %{
              id: saved.id,
              title: parts(saved.title, pattern),
              sentences: Enum.map(shown, &hit(&1, pattern)),
              more: length(rest)
            }
          end)

        %{total: length(found), results: results}
    end
  end

  # Small letters, and the straight form of each quotation mark.
  defp fold(text),
    do:
      text
      |> String.downcase()
      |> String.replace(["‘", "’"], "'")
      |> String.replace(["“", "”"], "\"")

  # A pattern that finds a folded word with either kind of mark.
  defp loose(word) do
    word
    |> Regex.escape()
    |> String.replace("'", "['‘’]")
    |> String.replace("\"", "[\"“”]")
  end

  defp has_all?(saved, words),
    do: contains_all?(saved.title <> "\n" <> App.Readable.plain(saved.blocks), words)

  defp contains_all?(text, words) do
    text = fold(text)
    Enum.all?(words, &String.contains?(text, &1))
  end

  # `{block, number, sentence, code?}`, with the numbers of the page itself.
  defp matches(saved, pattern) do
    for {block, index} <- Enum.with_index(saved.blocks),
        {sentence, number} <- Enum.with_index(Sentences.of(block)),
        Regex.match?(pattern, sentence),
        do: {index, number, String.trim(sentence), block["kind"] == "code"}
  end

  defp hit({block, number, sentence, code}, pattern) do
    {shown, cut} = shorten(sentence, pattern)
    %{block: block, sentence: number, cut: cut, code: code, parts: parts(shown, pattern)}
  end

  # A very long sentence is cut to what is around the first word found.
  defp shorten(sentence, pattern) do
    if String.length(sentence) <= @longest do
      {sentence, false}
    else
      [{at, _}] = Regex.run(pattern, sentence, return: :index, capture: :first)
      before = sentence |> binary_part(0, at) |> String.length()
      start = max(before - 100, 0)
      head = if start > 0, do: "…", else: ""
      tail = if start + @longest < String.length(sentence), do: "…", else: ""
      {head <> String.slice(sentence, start, @longest) <> tail, true}
    end
  end

  defp parts(text, pattern) do
    pattern
    |> Regex.split(text, include_captures: true)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&%{text: &1, found: Regex.match?(pattern, &1)})
  end
end
