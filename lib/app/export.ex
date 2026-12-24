defmodule App.Export do
  @moduledoc "Everything an owner saved, as one Markdown file."

  alias App.{Highlight, Repo, Saved}

  def markdown(owner_id) do
    highlights = Enum.group_by(Highlight.list(owner_id), & &1.saved_id)
    pages = Saved.of(owner_id) |> Repo.all() |> Enum.sort_by(& &1.id)

    Enum.map_join(pages, "\n---\n\n", &page(&1, Map.get(highlights, &1.id, [])))
  end

  defp page(saved, highlights) do
    facts =
      [
        saved.url != "" && "Source: <#{saved.url}>",
        "Site: #{escape(saved.site)}",
        saved.published != "" && "Published: #{saved.published}",
        saved.tags != [] && "Tags: #{escape(Enum.join(saved.tags, ", "))}",
        saved.favourite && "Favourite",
        saved.read && "Read",
        saved.archived && "Archived"
      ]
      |> Enum.filter(& &1)
      |> Enum.map_join(&"- #{&1}\n")

    marked =
      if highlights == [] do
        ""
      else
        "## Highlights\n\n" <>
          Enum.map_join(highlights, fn highlight ->
            note = if highlight.note == "", do: "", else: "#{escape(highlight.note)}\n\n"
            quoted(escape(highlight.quote)) <> "\n\n" <> note
          end) <> "## Text\n\n"
      end

    "# #{escape(saved.title)}\n\n#{facts}\n#{marked}#{Enum.map_join(saved.blocks, &block/1)}"
  end

  defp block(%{"kind" => "code", "spans" => spans}) do
    code = Enum.map_join(spans, & &1["text"])
    # A fence longer than any run of backticks in the code.
    longest = Regex.scan(~r/`+/, code) |> Enum.map(fn [run] -> byte_size(run) end)
    fence = String.duplicate("`", Enum.max([2 | longest]) + 1)
    "#{fence}\n#{code}\n#{fence}\n\n"
  end

  defp block(%{"kind" => kind, "spans" => spans}) do
    text = Enum.map_join(spans, &span/1)

    case kind do
      "h" -> "### #{text}\n\n"
      "li" -> "- #{text}\n\n"
      "ol" -> "1. #{text}\n\n"
      "quote" -> quoted(text) <> "\n\n"
      _ -> "#{text}\n\n"
    end
  end

  defp span(%{"text" => text, "href" => ""}), do: escape(text)

  defp span(%{"text" => text, "href" => href}),
    do: "[#{escape(text)}](<#{String.replace(href, ["<", ">"], "")}>)"

  defp quoted(text), do: text |> String.split("\n") |> Enum.map_join("\n", &"> #{&1}")

  # So that the text of a page stays text.
  defp escape(text) do
    text
    |> String.replace(~r/[\\`*_\[\]<>]/, "\\\\\\0")
    |> String.replace(~r/^(\s*)([#+-])/m, "\\1\\\\\\2")
  end
end
