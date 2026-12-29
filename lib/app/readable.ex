defmodule App.Readable do
  @moduledoc """
  The readable text of a web page: its title, site and date, and its text in blocks, without menus and forms.

  A block is `%{"kind" => kind, "spans" => spans}`, which can be stored as JSON. The kinds are `h` (heading), `p`, `li`,
  `ol` (an item of a numbered list), `quote` and `code`. A span is `%{"text" => text, "href" => href}`; `href` is empty
  or the address of a web page or a mailbox, never a script.
  """

  @dropped ~w(script style noscript template nav footer aside iframe svg canvas button input select textarea dialog menu
              video audio object head title)
  @blocks ~w(address article blockquote body center dd details div dl dt fieldset figcaption figure form h1 h2 h3 h4 h5
             h6 header hr html li main ol p pre section summary table tbody td tfoot th thead tr ul)
  # A character that no page uses, see `parse/1`.
  @mark "\uE000"

  @max_blocks 10_000
  @max_letters 1_000_000

  @doc "Fetches a page and reads it, in 8 seconds for both. The options are those of `App.Fetch.get/2`."
  def open(address, options \\ []), do: App.Fetch.get(address, options, &from/1)

  @doc "`{:ok, %{url: url, title: title, site: site, published: date or \"\", blocks: blocks}}` or `{:error, message}`."
  def from(%{url: url, type: type, body: body}) do
    with {:ok, text} <- decode(body, type) do
      if String.starts_with?(type, "text/plain"),
        do: found(paragraphs(text), url, host(url), host(url), ""),
        else: html(parse(text), url)
    end
  end

  @doc "The blocks as plain text, for an AI or a search."
  def plain(blocks) do
    Enum.map_join(blocks, "\n\n", fn %{"kind" => kind, "spans" => spans} ->
      text = Enum.map_join(spans, & &1["text"])
      if kind in ["li", "ol"], do: "- " <> text, else: text
    end)
  end

  defp found([], _url, _title, _site, _date),
    do:
      {:error,
       "No readable text was found on that page. If you can read it in your browser, copy its text and paste it here."}

  defp found(blocks, url, title, site, date) do
    title = String.slice(squash(title), 0, 300)
    site = String.slice(squash(site), 0, 100)
    {:ok, %{url: url, title: title, site: site, published: date, blocks: shorten(blocks)}}
  end

  # So that the page can still be shown and stored.
  defp shorten(blocks) do
    {kept, _} =
      Enum.flat_map_reduce(blocks, {0, 0}, fn block, {count, letters} ->
        letters = letters + Enum.sum_by(block["spans"], &String.length(&1["text"]))

        if count < @max_blocks and letters <= @max_letters,
          do: {[block], {count + 1, letters}},
          else: {:halt, nil}
      end)

    if length(kept) == length(blocks),
      do: blocks,
      else: kept ++ [block("p", [{"The rest of this long page was left out.", ""}])]
  end

  defp host(url), do: String.replace_prefix(URI.parse(url).host || "", "www.", "")

  defp squash(text), do: text |> String.split() |> Enum.join(" ")

  defp paragraphs(text) do
    text
    |> String.split(~r/\r?\n[ \t]*\r?\n/)
    |> Enum.flat_map(&List.wrap(block("p", [{&1, ""}])))
  end

  # Letters

  @western ["iso-8859-1", "windows-1252", "latin1", "us-ascii"]
  # Where windows-1252 differs from Unicode's first 256 characters.
  @quotes Map.new(
            Enum.zip(
              [0x80, 0x82, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89, 0x8A, 0x8B, 0x8C, 0x8E, 0x91] ++
                [0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9A, 0x9B, 0x9C, 0x9E, 0x9F],
              ~c"€‚ƒ„…†‡ˆ‰Š‹ŒŽ‘’“”•–—˜™š›œžŸ"
            )
          )

  # A letter that only makes sense in UTF-8, for a page that does not say what it is in and has a broken one elsewhere.
  @utf8 ~r/[\xC3-\xDF][\x80-\xBF]|[\xE0-\xEF][\x80-\xBF]{2}/

  defp decode(body, type) do
    charset =
      case Regex.run(~r/charset\s*=\s*["']?([\w-]+)/i, type) ||
             Regex.run(~r/<meta[^>]+charset\s*=\s*["']?([\w-]+)/i, body) do
        [_, name] -> String.downcase(name)
        nil -> nil
      end

    cond do
      # No letters of one byte or of UTF-8.
      String.contains?(body, <<0>>) ->
        {:error,
         "The letters of that page can’t be read. Open it in your browser, copy its text and paste it here."}

      String.valid?(body) ->
        {:ok, body}

      charset in ["utf-8", "utf8"] ->
        {:ok, String.replace_invalid(body)}

      charset == nil and body =~ @utf8 ->
        {:ok, String.replace_invalid(body)}

      charset == nil or charset in @western ->
        {:ok, western(body)}

      true ->
        {:error,
         "The letters of that page can’t be read. Open it in your browser, copy its text and paste it here."}
    end
  end

  defp western(body), do: for(<<c <- body>>, into: "", do: <<Map.get(@quotes, c, c)::utf8>>)

  # The page

  # The page is a tree of texts and of `{tag, attrs, children, sizes}`. The sizes are worked out once, from the inside out:
  # counting them again at each level would take hours for a page that has thousands of them.
  #
  # `length` is all of the text, `links` what of it is in links, and `prose` how much running text there is: paragraphs and
  # the like, and long text that stands in no paragraph.
  defp element(tag, attrs, children) do
    sizes = Enum.reduce(children, %{length: 0, links: 0, prose: 0}, &add(sizes(&1), &2))

    sizes =
      cond do
        tag == "a" ->
          %{sizes | links: sizes.length}

        tag in ~w(p pre blockquote ul ol) ->
          %{sizes | prose: max(sizes.length - 2 * sizes.links, 0)}

        true ->
          sizes
      end

    {tag, attrs, children, sizes}
  end

  defp sizes({_, _, _, sizes}), do: sizes

  defp sizes(text) do
    length = String.length(String.trim(text))
    %{length: length, links: 0, prose: if(length >= 80, do: length, else: 0)}
  end

  defp add(a, b),
    do: %{length: a.length + b.length, links: a.links + b.links, prose: a.prose + b.prose}

  # The parser drops the space between two elements when nothing else is there, which would join the words of two links.
  # A mark before it keeps it, and is taken out again afterwards.
  defp parse(html) do
    html = String.replace(html, @mark, "")
    {:ok, nodes} = Floki.parse_document(Regex.replace(~r/>(\s+)</, html, ">#{@mark}\\1<"))
    element("page", [], tree(nodes))
  end

  # Without comments and instructions such as `<?xml ?>`.
  defp tree(nodes) do
    Enum.flat_map(nodes, fn
      {tag, attrs, children} when is_binary(tag) and is_list(children) ->
        attrs = for {name, value} <- attrs, do: {name, String.replace(value, @mark, "")}
        [element(tag, attrs, tree(children))]

      text when is_binary(text) ->
        [String.replace(text, @mark, "")]

      _ ->
        []
    end)
  end

  # The elements with this tag, in the order of the page.
  defp all(node, tag), do: node |> all(tag, []) |> Enum.reverse()

  defp all({tag, _, children, _} = node, wanted, found) do
    found = if tag == wanted, do: [node | found], else: found
    Enum.reduce(children, found, &all(&1, wanted, &2))
  end

  defp all(_text, _wanted, found), do: found

  defp html(page, url) do
    metas = for {_, attrs, _, _} <- all(page, "meta"), do: attrs

    title =
      meta(metas, "property", "og:title") || title(page) || words(all(page, "h1")) || host(url)

    site = meta(metas, "property", "og:site_name") || host(url)

    base =
      case all(page, "base") do
        [{_, attrs, _, _} | _] -> merge(url, attr(attrs, "href")) || url
        [] -> url
      end

    root = page |> clean(sizes(page).length) |> hd() |> root()
    blocks = blocks(root, base, false)
    # A page that is only a list of links.
    blocks =
      if Enum.all?(blocks, &(&1["kind"] == "h")), do: blocks(root, base, true), else: blocks

    blocks |> drop_repeated_title(title) |> found(url, title, site, date(metas, page))
  end

  defp meta(metas, name, value) do
    Enum.find_value(metas, fn attrs ->
      text = squash(attr(attrs, "content"))
      if attr(attrs, name) == value and text != "", do: text
    end)
  end

  # The parser leaves `&amp;` and the like in a <title> as they are.
  defp title(page) do
    if text = words(all(page, "title")) do
      {:ok, nodes} = Floki.parse_fragment(String.replace(text, "<", "&lt;"))
      Floki.text(nodes)
    end
  end

  # The text of the first of them, or nil.
  defp words([]), do: nil

  defp words([first | _]) do
    text = squash(text(first))
    if text != "", do: text
  end

  defp text(node), do: node |> texts([]) |> Enum.reverse() |> IO.iodata_to_binary()

  defp texts({_, _, children, _}, done), do: Enum.reduce(children, done, &texts/2)
  defp texts(text, done), do: [text | done]

  # What the page says about itself, or its only date. Any other can be the date of something it tells about.
  defp date(metas, page) do
    times = for {_, attrs, _, _} <- all(page, "time"), attr(attrs, "datetime") != "", do: attrs

    own =
      Enum.find(
        times,
        &(attr(&1, "itemprop") == "datePublished" or List.keymember?(&1, "pubdate", 0))
      )

    own = own || if(match?([_], times), do: hd(times), else: [])

    [
      meta(metas, "property", "article:published_time"),
      meta(metas, "itemprop", "datePublished"),
      meta(metas, "name", "date"),
      attr(own, "datetime")
    ]
    |> Enum.find_value("", fn value ->
      with [_, day] <- Regex.run(~r/^\s*(\d{4}-\d{2}-\d{2})/, value || ""),
           {:ok, _} <- Date.from_iso8601(day) do
        day
      else
        _ -> nil
      end
    end)
  end

  # Takes out what is not part of the text, by the kind of element only: names like `related` or `share` are also given to
  # parts of the text, and nobody would notice what is missing. A form can be a wrapper of the whole page.
  defp clean({tag, attrs, children, sizes}, total) do
    if tag in @dropped or hidden?(attrs) or (tag == "form" and 2 * sizes.length < total),
      do: [],
      else: [element(tag, attrs, Enum.flat_map(children, &clean(&1, total)))]
  end

  defp clean(text, _total), do: [text]

  defp attr(attrs, name) do
    case List.keyfind(attrs, name, 0) do
      {_, value} -> value
      nil -> ""
    end
  end

  defp hidden?(attrs) do
    List.keymember?(attrs, "hidden", 0) or attr(attrs, "aria-hidden") == "true" or
      attr(attrs, "style") =~ ~r/display\s*:\s*none/i or
      attr(attrs, "role") in ["navigation", "complementary", "banner", "contentinfo", "search"]
  end

  # The element that holds the article: the one the page names, else its <article> or <main> with most of the paragraphs,
  # else the smallest one with all of them.
  defp root(page) do
    named = find(page, &(attr(&1, "itemprop") == "articleBody"))
    if named && sizes(named).length >= 200, do: named, else: container(page)
  end

  # The first element whose attributes `right?` accepts.
  defp find({_, attrs, children, _} = node, right?),
    do: if(right?.(attrs), do: node, else: Enum.find_value(children, &find(&1, right?)))

  defp find(_text, _right?), do: nil

  defp container(page) do
    total = sizes(page).prose
    main = find(page, &(attr(&1, "role") == "main"))

    Enum.find_value([all(page, "article"), List.wrap(main) ++ all(page, "main")], fn found ->
      largest = Enum.max_by(found, &sizes(&1).prose, fn -> nil end)
      if (total > 0 and largest) && 2 * sizes(largest).prose >= total, do: largest
    end) || narrow(page, total)
  end

  # Goes down as long as one child has every paragraph.
  defp narrow({_, _, children, _} = node, total) do
    inner =
      Enum.find(children, fn
        {tag, _, _, sizes} -> tag not in ~w(p pre blockquote ul ol) and sizes.prose == total
        _ -> false
      end)

    if total > 0 and inner, do: narrow(inner, total), else: node
  end

  defp blocks(root, base, menus?) do
    %{done: [], spans: [], base: base, text?: menus?}
    |> walk(root, "p")
    |> flush("p")
    |> Map.fetch!(:done)
    |> Enum.reverse()
  end

  # `acc` has the blocks that are done and the spans of the one that is open, both in reverse, and whether the text has begun.
  defp walk(acc, {tag, attrs, children, sizes} = node, kind) do
    cond do
      tag == "pre" ->
        acc |> flush(kind) |> close("code", [{raw(node), ""}])

      tag == "br" ->
        line_break(acc, kind)

      tag == "a" and not Enum.any?(children, &block?/1) ->
        push(acc, text(node), merge(acc.base, attr(attrs, "href")) || "")

      tag in ["ul", "ol"] and not acc.text? and links_only?(children, sizes) ->
        flush(acc, kind)

      tag in @blocks ->
        inner = kind_of(tag, kind)
        children |> Enum.reduce(flush(acc, kind), &walk(&2, &1, inner)) |> flush(inner)

      true ->
        Enum.reduce(children, acc, &walk(&2, &1, kind))
    end
  end

  defp walk(acc, text, _kind), do: push(acc, String.replace(text, ~r/\s+/u, " "), "")

  defp block?({tag, _, _, _}), do: tag in @blocks
  defp block?(_), do: false

  # Many pages of old have two line breaks between paragraphs.
  defp line_break(acc, kind) do
    case Enum.find(acc.spans, fn {text, _} -> String.trim(text) != "" or text == "\n" end) do
      {"\n", _} -> flush(acc, kind)
      _ -> push(acc, "\n", "")
    end
  end

  # Before the text, a list of nothing but links is a menu.
  defp links_only?(children, sizes),
    do:
      Enum.count(children, &match?({"li", _, _, _}, &1)) >= 4 and
        5 * sizes.links > 4 * sizes.length

  defp kind_of("h" <> level, _) when level in ~w(1 2 3 4 5 6), do: "h"
  defp kind_of("blockquote", _), do: "quote"
  defp kind_of("ul", _), do: "ul"
  defp kind_of("ol", _), do: "olist"
  defp kind_of("li", "olist"), do: "ol"
  defp kind_of("li", _), do: "li"
  defp kind_of(_, kind) when kind in ["quote", "li", "ol"], do: kind
  defp kind_of(_, _), do: "p"

  defp push(acc, text, href), do: %{acc | spans: [{text, href} | acc.spans]}

  defp flush(acc, kind) do
    kind = if kind in ["ul", "olist"], do: "p", else: kind
    close(%{acc | spans: []}, kind, Enum.reverse(acc.spans))
  end

  defp close(acc, kind, spans) do
    case block(kind, spans) do
      nil -> acc
      block -> %{acc | done: [block | acc.done], text?: acc.text? or kind == "p"}
    end
  end

  defp raw({"br", _, _, _}), do: "\n"
  defp raw({_, _, children, _}), do: Enum.map_join(children, &raw/1)
  defp raw(text), do: text

  # A block, or nil if it has no text.
  defp block("code", [{text, _}]) do
    text = text |> String.replace("\r\n", "\n") |> String.trim("\n") |> String.trim_trailing()
    if text != "", do: %{"kind" => "code", "spans" => [%{"text" => text, "href" => ""}]}
  end

  defp block(kind, spans) do
    spans = for {text, href} <- tidy(spans), do: %{"text" => text, "href" => href}
    if spans != [], do: %{"kind" => kind, "spans" => spans}
  end

  # One space between words, none at the start and the end, and neighbours with the same address joined.
  defp tidy(spans) do
    spans
    |> Enum.reduce([], fn {text, href}, done ->
      text = String.replace(text, ~r/\s+/u, " ")
      space? = done == [] or String.ends_with?(elem(hd(done), 0), " ")
      text = if space?, do: String.trim_leading(text), else: text

      case done do
        _ when text == "" -> done
        [{before, ^href} | rest] -> [{before <> text, href} | rest]
        _ -> [{text, href} | done]
      end
    end)
    |> trim_end()
    |> Enum.reverse()
  end

  defp trim_end([{" ", _} | rest]), do: trim_end(rest)
  defp trim_end([{last, href} | rest]), do: [{String.trim_trailing(last), href} | rest]
  defp trim_end([]), do: []

  defp merge(_base, ""), do: nil

  defp merge(base, href) do
    href = URI.encode(String.trim(href), &(&1 == ?% or URI.char_unescaped?(&1)))
    url = base |> URI.merge(href) |> URI.to_string()
    if url =~ ~r/\A(https?:\/\/|mailto:)/i, do: url
  rescue
    ArgumentError -> nil
    URI.Error -> nil
  end

  defp drop_repeated_title([%{"kind" => "h"} = first | rest] = blocks, title) do
    if String.starts_with?(String.downcase(title), String.downcase(plain([first]))),
      do: rest,
      else: blocks
  end

  defp drop_repeated_title(blocks, _title), do: blocks
end
