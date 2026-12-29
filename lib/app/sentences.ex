defmodule App.Sentences do
  @moduledoc """
  Divides the text of a block into sentences exactly as the page does (`Reader.sentences` in Elm), so that a place, a
  found sentence and a highlight mean the same on both sides.
  """

  @ends [".", "!", "?", "…", ".\"", "!\"", "?\"", ".”", "!”", "?”", ".)"]
  # The library gets this much of a sentence, more than it ever shows. A block of code is one sentence and can be
  # very long.
  @longest 700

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
  What the library shows of a place: its sentence, whether it is cut, and whether it is a block of code. A long one is
  cut between words, without a sign. nil if there is no such sentence.
  """
  def around(blocks, block, number)
      when is_integer(block) and block >= 0 and is_integer(number) and number >= 0 do
    with %{} = here <- Enum.at(blocks, block),
         sentence when is_binary(sentence) <- Enum.at(of(here), number) do
      code = here["kind"] == "code"
      # The first line of code keeps its indentation.
      sentence = if code, do: String.trim_trailing(sentence), else: String.trim(sentence)

      if String.length(sentence) > @longest do
        kept = sentence |> String.slice(0, @longest) |> String.replace(~r/\s+\S*$/u, "")
        %{"sentence" => kept, "cut" => true, "code" => code}
      else
        %{"sentence" => sentence, "cut" => false, "code" => code}
      end
    else
      _ -> nil
    end
  end

  def around(_blocks, _block, _number), do: nil

  @doc """
  How far a sentence is in its text, in thousandths, counted as the page counts (`Reader.progressOf`): in UTF-16 units.
  """
  def progress(blocks, block, number) do
    lengths =
      for {content, index} <- Enum.with_index(blocks),
          {sentence, n} <- Enum.with_index(of(content)),
          do: {{index, n}, units(sentence)}

    before = lengths |> Enum.take_while(fn {at, _} -> at != {block, number} end) |> sum()
    min(999, round(1000 * before / max(1, sum(lengths))))
  end

  defp sum(lengths), do: lengths |> Enum.map(&elem(&1, 1)) |> Enum.sum()

  defp units(text), do: div(byte_size(:unicode.characters_to_binary(text, :utf8, :utf16)), 2)
end
