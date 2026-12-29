defmodule App.ReadableTest do
  use ExUnit.Case, async: true

  alias App.Readable

  defp from(body, type \\ "text/html; charset=utf-8"),
    do: Readable.from(%{url: "https://example.org/a/b", type: type, body: body})

  defp blocks(html) do
    {:ok, %{blocks: blocks}} = from("<html><body>#{html}</body></html>")
    blocks
  end

  defp plain(html), do: html |> blocks() |> Readable.plain()

  test "the title, the site, the date and the text of a page, without what is around it" do
    page = """
    <html><head><title>Plums - Orchard</title>
    <meta property="og:title" content="Plums"><meta property="og:site_name" content="Orchard">
    <meta property="article:published_time" content="2026-03-04T10:00:00Z"></head>
    <body><nav><a href="/">Home</a></nav><div class="layout has-sidebar">
    <article><h1>Plums</h1><p>Pick them when they give a little. Read <a href="/jam">about jam</a>.</p><h2>Later</h2>
    <pre>sugar = 1
      fruit = 2</pre><blockquote><p>Patience.</p></blockquote><ul><li>Wash.</li></ul><ol><li>Cook.</li></ol></article></div>
    <footer>Imprint</footer></body></html>
    """

    assert {:ok,
            %{
              title: "Plums",
              site: "Orchard",
              published: "2026-03-04",
              url: "https://example.org/a/b",
              blocks: blocks
            }} = from(page)

    assert blocks == [
             %{
               "kind" => "p",
               "spans" => [
                 %{"text" => "Pick them when they give a little. Read ", "href" => ""},
                 %{"text" => "about jam", "href" => "https://example.org/jam"},
                 %{"text" => ".", "href" => ""}
               ]
             },
             %{"kind" => "h", "spans" => [%{"text" => "Later", "href" => ""}]},
             %{
               "kind" => "code",
               "spans" => [%{"text" => "sugar = 1\n  fruit = 2", "href" => ""}]
             },
             %{"kind" => "quote", "spans" => [%{"text" => "Patience.", "href" => ""}]},
             %{"kind" => "li", "spans" => [%{"text" => "Wash.", "href" => ""}]},
             %{"kind" => "ol", "spans" => [%{"text" => "Cook.", "href" => ""}]}
           ]

    assert blocks |> Jason.encode!() |> Jason.decode!() == blocks

    assert Readable.plain(blocks) ==
             "Pick them when they give a little. Read about jam.\n\nLater\n\nsugar = 1\n  fruit = 2\n\nPatience.\n\n- Wash.\n\n- Cook."
  end

  test "a page that says nothing about itself is named after its title or its address" do
    assert {:ok, %{title: "T & U", site: "example.org", published: ""}} =
             from("<title> T &amp;\n U </title><p>Text")

    assert {:ok, %{title: "example.org"}} = from("<p>Text")
    assert {:ok, %{published: ""}} = from(~s(<meta name="date" content="2026-99-99"><p>Text))
  end

  test "no part of an article in several containers is lost" do
    long = String.duplicate("Long part. ", 200)
    short = String.duplicate("Short part. ", 80)
    lead = "The lead stands above."

    for tag <- ["article", "main", "div"],
        parts <- [
          "<section><p>#{long}</p></section><section><p>#{short}</p></section>",
          "<p>#{lead}</p><div><p>#{long}</p></div><div><p>#{short}</p></div>",
          "<div>#{short}</div><div><p>#{long}</p></div>"
        ] do
      text = plain("<div><#{tag}>#{parts}</#{tag}></div>")
      assert text =~ "Long part."
      assert text =~ "Short part."
      if parts =~ lead, do: assert(text =~ lead)
    end
  end

  test "what an element is called says nothing about it" do
    text =
      plain(
        ~s(<article><p>Start.</p><section id="related"><p>One.</p></section><div class="comments share ad"><p>Two.</p></div></article>)
      )

    assert text == "Start.\n\nOne.\n\nTwo."
  end

  test "menus, forms, scripts and what is hidden are left out" do
    for gone <- [
          "<nav>x</nav>",
          "<footer>x</footer>",
          "<aside>x</aside>",
          "<form>x</form>",
          "<script>x</script>",
          "<style>x</style>",
          "<button>x</button>",
          "<p hidden>x</p>",
          ~s(<p aria-hidden="true">x</p>),
          ~s(<p style="color: red; display: none">x</p>),
          ~s(<div role="navigation">x</div>),
          "<!-- x -->"
        ] do
      assert plain("<p>Before the gap.</p>#{gone}<p>After the gap.</p>") ==
               "Before the gap.\n\nAfter the gap.",
             gone
    end
  end

  test "a list of nothing but links is a menu before the text, and a part of it after that" do
    menu = "<ul>" <> Enum.map_join(1..4, &"<li><a href='/#{&1}'>link</a></li>") <> "</ul>"
    assert plain("#{menu}<p>Text.</p>") == "Text."
    assert plain("<p>Text.</p>#{menu}") == "Text.\n\n- link\n\n- link\n\n- link\n\n- link"
  end

  test "two line breaks start a paragraph" do
    assert plain("<b>One</b>\n<br>line") == "One line"
    assert plain("One<br>line.<br> <br/>\n<br>Two") == "One line.\n\nTwo"
  end

  test "a page that is all one form is read" do
    assert plain("<form><p>All of it.</p></form>") == "All of it."
  end

  test "the space between two elements stays" do
    assert plain(~s(<p><a href="/a">Ann</a> <a href="/b">Bee</a> and <b>x</b>\n<i>y</i><br>z</p>)) ==
             "Ann Bee and x y z"

    assert plain("<pre><b>a</b>  <b>b</b>\n\n  <i>c</i></pre>") == "a  b\n\n  c"
    refute Jason.encode!(blocks("<p title='1 > <2'>a\uE000b <i>c</i> <i>d</i></p>")) =~ "\uE000"
  end

  test "only links to web pages and mail keep their address" do
    for {href, kept} <- [
          {"c?d=e f", "https://example.org/a/c?d=e%20f"},
          {"//other.example/x", "https://other.example/x"},
          {"mailto:a@example.org", "mailto:a@example.org"},
          {"javascript:alert(1)", ""},
          {" java\nscript:alert(1)", ""},
          {"JAVASCRIPT:alert(1)", ""},
          {"data:text/html,x", ""},
          {"http://[", ""}
        ] do
      [%{"spans" => [%{"text" => "link", "href" => got}]}] =
        blocks(~s(<p><a href="#{href}">link</a></p>))

      assert if(kept == "", do: not (got =~ ~r/^(?!https?:|mailto:)./), else: got == kept),
             "#{href}: #{got}"
    end
  end

  test "older ways to write letters are understood, and what can't be read is an error" do
    old = "<p>caf\xE9 \x93Zo\xEB\x94 \x80</p>"

    assert {:ok, %{blocks: [%{"spans" => [%{"text" => "café “Zoë” €"}]}]}} =
             from(old, "text/html; charset=windows-1252")

    assert {:ok, %{blocks: [%{"spans" => [%{"text" => "café “Zoë” €"}]}]}} =
             from(old, "text/html")

    assert {:ok, %{blocks: [%{"spans" => [%{"text" => "café"}]}]}} =
             from("<meta charset=latin1><p>caf\xE9", "text/html")

    assert {:ok, %{blocks: [%{"spans" => [%{"text" => "café"}]}]}} =
             from("<meta charset=latin1><p>café", "text/html; charset=utf-8")

    assert {:error,
            "The letters of that page can’t be read. Open it in your browser, copy its text and paste it here."} =
             from("<p>\x82\xB1\x82\xF1", "text/html; charset=shift_jis")

    assert {:ok, %{blocks: [_]}} = from("<p>ab\xFFcd", "text/html; charset=utf-8")
  end

  test "plain text becomes paragraphs" do
    assert {:ok, %{title: "example.org", blocks: blocks}} =
             from("One\r\nline <b>.\r\n\r\n\r\nTwo", "text/plain")

    assert Readable.plain(blocks) == "One line <b>.\n\nTwo"
  end

  test "a page without text is an error, and strange ones are no crash" do
    assert {:error,
            "No readable text was found on that page. If you can read it in your browser, copy its text and paste it here."} =
             from("<html><body><img src=x></body></html>")

    assert {:error,
            "No readable text was found on that page. If you can read it in your browser, copy its text and paste it here."} =
             from("")

    assert plain(String.duplicate("<div>", 20_000) <> "deep") == "deep"
    assert plain("</p></div><p>a<table><td>b<li>c") =~ "b"
  end

  test "what is not text in the source of a page is passed over" do
    for first <- [
          ~s(<?xml version="1.0" encoding="UTF-8"?>),
          "<?php echo 1 ?>",
          "<!DOCTYPE html>",
          "<!-- x -->"
        ] do
      assert plain_of(first <> "<html><body><p>hi</p></body></html>") == "hi", first
      assert plain("<p>a</p>#{first}<p>b</p>") =~ "a\n\n", first
    end
  end

  defp plain_of(page) do
    {:ok, %{blocks: blocks}} = from(page)
    Readable.plain(blocks)
  end

  # Work and not time is measured, so that a busy computer makes no difference. What is done for each level times all that is
  # in it is four times the work for a page of twice the size, and hours for one of the largest.
  test "a page made to keep the server busy takes no more work than its size" do
    text = String.duplicate("text ", 60)
    list = "<h1>x</h1><ul><li><a>x</a><li><a>x</a><li><a>x</a><li><a>x</a></ul>"

    for {part, count} <- [
          {"<div>", 10_000},
          {"<form>", 10_000},
          {"<article>", 10_000},
          {"<ul><li>", 10_000},
          {list, 2_000},
          {"<b> </b><br>", 10_000}
        ] do
      [one, two] = for n <- [count, 2 * count], do: work(String.duplicate(part, n) <> text)
      assert two < 3 * one, "#{part}: #{one}, then #{two}"
    end
  end

  # In a new process, whose memory is as empty each time.
  defp work(page) do
    Task.async(fn ->
      from(page)
      self() |> Process.info(:reductions) |> elem(1)
    end)
    |> Task.await(:infinity)
  end

  test "of a very long page the start is kept, and it says so" do
    {:ok, %{blocks: blocks}} = from(String.duplicate("<p>One.</p>", 12_000))
    assert length(blocks) == 10_001
    assert Readable.plain([List.last(blocks)]) == "The rest of this long page was left out."

    {:ok, %{blocks: blocks}} =
      from(String.duplicate("<p>#{String.duplicate("a", 999)}</p>", 1_500))

    assert length(blocks) in 1_000..1_003
  end

  test "a page of nothing but links is not empty" do
    links = Enum.map_join(1..5, &"<li><a href='/#{&1}'>link #{&1}</a></li>")
    assert plain("<h2>Links</h2><ul>#{links}</ul>") =~ "Links\n\n- link 1"
  end

  test "a date somewhere in the page is not its own" do
    one = "<p>By me, <time datetime='2026-03-04T10:00'>today</time></p>"
    assert {:ok, %{published: "2026-03-04"}} = from(one)
    assert {:ok, %{published: ""}} = from(one <> "<p><time datetime='1998-04-01'>then</time></p>")

    assert {:ok, %{published: "2026-05-06"}} =
             from(one <> "<time itemprop=datePublished datetime='2026-05-06'>x</time>")
  end

  test "one broken letter does not spoil the others" do
    assert {:ok, %{blocks: [%{"spans" => [%{"text" => "größe" <> _}]}]}} =
             from("<p>größe \xFF", "text/html")

    assert {:error, "The letters" <> _} =
             from(:unicode.characters_to_binary("<p>hi", :utf8, :utf16), "text/html")
  end

  test "an address is opened and read, or says what is wrong" do
    assert {:error, "Addresses in private networks" <> _} = Readable.open("http://127.0.0.1/")
  end
end
