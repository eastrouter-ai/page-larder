defmodule App.Sentences do
  @moduledoc """
  Divides the text of a block into sentences exactly as the page does (`Reader.sentences` in Elm), so that a place, a
  found sentence and a highlight mean the same on both sides.
  """

  @ends [".", "!", "?", "…", ".\"", "!\"", "?\"", ".”", "!”", "?”", ".)"]
  # Longer ones are cut where they are shown outside the text. A block of code is one sentence and can be very long.
  @longest 400
  @around 700

  def plain(block), do: Enum.map_join(block["spans"], & &1["text"])

  @doc "The sentences of a block, with the spaces they have."
  def of(%{"kind" => "code"} = block), do: [plain(block)]
  def of(block), do: split(String.split(plain(block), " "), [], [])

  defp split([], _open, done), do: Enum.reverse(done)

  defp split([word | rest], open, done) do
    open = [word | open]

    if rest == [] or (String.ends_with?(word, @ends) and starts_new?(rest)),
      do: split(rest, [], [open |> Enum.reverse() |> Enum.join(" ") | done]),
      else: split(rest, open, done)
  end

  # "e.g. this" goes on: a new sentence does not start with a small letter.
  defp starts_new?([<<first, _::binary>> | _]) when first in ?a..?z, do: false
  defp starts_new?(_), do: true

  @doc """
  What the library shows of a place: its sentence, the one before it in the same paragraph, the rest of the paragraph
  and the next paragraph. nil if there is no such sentence.
  """
  def around(blocks, block, number)
      when is_integer(block) and block >= 0 and is_integer(number) and number >= 0 do
    with %{} = here <- Enum.at(blocks, block),
         sentences = of(here),
         sentence when is_binary(sentence) <- Enum.at(sentences, number) do
      {text, cut} = cut(String.trim(sentence), @longest)

      before =
        if number > 0,
          do: sentences |> Enum.at(number - 1) |> String.trim() |> cut(@longest) |> elem(0),
          else: ""

      next =
        case Enum.at(blocks, block + 1) do
          %{"kind" => "p"} = following -> run(of(following), block + 1, 0)
          _ -> []
        end

      %{
        "sentence" => text,
        "cut" => cut,
        "before" => before,
        "after" => run(Enum.drop(sentences, number + 1), block, number + 1),
        "next" => next
      }
    else
      _ -> nil
    end
  end

  def around(_blocks, _block, _number), do: nil

  # `[block, number, text]` of as many sentences as can be in sight.
  defp run(sentences, block, from) do
    sentences
    |> Enum.with_index(from)
    |> Enum.reduce_while({[], 0}, fn {sentence, number}, {done, length} ->
      {text, _} = cut(String.trim(sentence), @around - length)
      done = [[block, number, text] | done]
      length = length + String.length(text)
      if length < @around, do: {:cont, {done, length}}, else: {:halt, {done, length}}
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  defp cut(text, longest) do
    if String.length(text) > longest,
      do: {String.slice(text, 0, longest) <> "…", true},
      else: {text, false}
  end
end
