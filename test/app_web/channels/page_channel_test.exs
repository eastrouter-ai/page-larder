defmodule AppWeb.PageChannelTest do
  use AppWeb.ChannelCase

  defp socket_of(owner_id), do: socket(AppWeb.UserSocket, nil, %{owner_id: owner_id})

  defp join(owner_id), do: subscribe_and_join(socket_of(owner_id), "page:#{owner_id}")

  setup do: %{me: owner_id(), other: owner_id()}

  test "joining the page of someone else is refused", %{me: me, other: other} do
    assert {:error, %{message: "Not found."}} = subscribe_and_join(socket_of(me), "page:#{other}")
  end

  test "an unknown event gets an error and breaks nothing", %{me: me} do
    {:ok, _, socket} = join(me)

    for _ <- 1..2 do
      ref = push(socket, "nobody:knows", %{})
      assert_reply ref, :error, %{message: message}
      assert message =~ "nobody:knows"
    end
  end

  test "a page is saved once, without its menus", %{me: me, other: other} do
    {:ok, %{pages: [], highlights: []}, socket} = join(me)
    ref = push(socket, "page:save", %{"address" => " sample.example/tide-pools "})
    assert_reply ref, :ok, %{id: id}
    assert_push "page:saved", %{id: ^id, title: "The quiet life of tide pools"}
    ref = push(socket, "page:save", %{"address" => "https://sample.example/tide-pools"})
    assert_reply ref, :ok, %{id: ^id}

    ref = push(socket, "page:open", %{"id" => id})
    assert_reply ref, :ok, %{blocks: blocks}
    refute App.Readable.plain(blocks) =~ "Advertisement"
    assert [%{id: ^id}] = App.Saved.list(me)
    assert [] = App.Saved.list(other)
  end

  test "someone else can't open, change, mark or find a page", %{me: me, other: other} do
    {:ok, %{id: id}} = App.Saved.paste(me, "Mine", "A secret sentence.")
    {:ok, _, socket} = join(other)
    ref = push(socket, "page:open", %{"id" => id})
    assert_reply ref, :error, _
    ref = push(socket, "page:tags", %{"id" => id, "tags" => "x"})
    assert_reply ref, :error, _

    ref =
      push(socket, "highlight:save", %{
        "saved_id" => id,
        "block" => 0,
        "first" => 0,
        "last" => 0,
        "quote" => "A secret sentence.",
        "note" => ""
      })

    assert_reply ref, :error, _
    ref = push(socket, "search", %{"query" => "secret"})
    assert_reply ref, :ok, %{results: []}
    ref = push(socket, "page:delete", %{"id" => id})
    assert_reply ref, :ok, _
    assert [_] = App.Saved.list(me)
  end

  test "pasted text is searched, highlighted, exported and deleted", %{me: me} do
    {:ok, _, socket} = join(me)

    ref =
      push(socket, "page:paste", %{
        "title" => "Soup",
        "text" => "# Soup\n\nChop the leeks. Then *wait*.\n\n- salt\n- pepper"
      })

    assert_reply ref, :ok, %{id: id}

    ref = push(socket, "search", %{"query" => "LEEKS"})
    assert_reply ref, :ok, %{results: [%{id: ^id, sentences: [%{block: 1, parts: parts}]}]}
    assert %{text: "leeks", found: true} in parts

    mark = %{
      "saved_id" => id,
      "block" => 1,
      "first" => 0,
      "last" => 0,
      "quote" => "Chop the leeks.",
      "note" => "thinly"
    }

    ref = push(socket, "highlight:save", mark)
    assert_reply ref, :ok, %{id: highlight}
    ref = push(socket, "highlight:save", %{mark | "note" => "very thinly"})
    assert_reply ref, :ok, %{id: ^highlight}

    ref = push(socket, "export", %{})
    assert_reply ref, :ok, %{text: text}
    assert text =~ "# Soup"
    assert text =~ "> Chop the leeks."
    assert text =~ "very thinly"
    assert text =~ "Then \\*wait\\*."

    ref = push(socket, "page:delete", %{"id" => id})
    assert_reply ref, :ok, _
    assert [] = App.Highlight.list(me)
  end

  test "tags, flags, progress and reading settings are kept", %{me: me} do
    {:ok, %{id: id}} = App.Saved.paste(me, "Soup", "Leeks.")
    {:ok, _, socket} = join(me)

    for {event, payload} <- [
          {"page:tags", %{"id" => id, "tags" => " Food, food ,  Winter "}},
          {"page:flag", %{"id" => id, "flag" => "favourite", "value" => true}},
          {"page:progress", %{"id" => id, "progress" => 4000}},
          {"prefs:set", %{"size" => "large", "width" => "narrow"}}
        ] do
      ref = push(socket, event, payload)
      assert_reply ref, :ok, _
    end

    assert [%{tags: ["food", "winter"], favourite: true, progress: 1000}] = App.Saved.list(me)
    assert %{size: "large", width: "narrow"} = App.Prefs.get(me)
    App.UserData.delete_all(me)
    assert [] = App.Saved.list(me)
  end

  test "a search uses every word, counts all matches and refuses to be cut", %{me: me} do
    for n <- 1..51, do: {:ok, _} = App.Saved.paste(me, "Soup #{n}", "a b c d e f g h")
    {:ok, _, socket} = join(me)

    ref = push(socket, "search", %{"query" => "soup"})
    assert_reply ref, :ok, %{total: 51, results: results}
    assert length(results) == 50

    ref = push(socket, "search", %{"query" => "a b c d e f g h missing"})
    assert_reply ref, :ok, %{total: 0, results: []}

    ref = push(socket, "search", %{"query" => String.duplicate("a ", 251)})
    assert_reply ref, :error, %{message: message}
    assert message =~ "more than 500 characters"
  end

  test "a remark or tags that are too long are refused, not cut", %{me: me} do
    {:ok, %{id: id}} = App.Saved.paste(me, "Soup", "Leeks.")
    {:ok, _, socket} = join(me)

    mark = %{
      "saved_id" => id,
      "block" => 0,
      "first" => 0,
      "last" => 0,
      "quote" => "Leeks.",
      "note" => String.duplicate("x", 5001)
    }

    ref = push(socket, "highlight:save", mark)
    assert_reply ref, :error, %{message: message}
    assert message =~ "up to 5,000 characters"
    assert [] = App.Highlight.list(me)

    ref = push(socket, "highlight:save", %{mark | "note" => String.duplicate("x", 5000)})
    assert_reply ref, :ok, _

    for tags <- [String.duplicate("x", 41), Enum.map_join(1..21, ",", &"t#{&1}")] do
      ref = push(socket, "page:tags", %{"id" => id, "tags" => tags})
      assert_reply ref, :error, _
    end

    assert [%{tags: []}] = App.Saved.list(me)
    ref = push(socket, "page:tags", %{"id" => id, "tags" => Enum.map_join(1..20, ",", &"t#{&1}")})
    assert_reply ref, :ok, _
  end
end
