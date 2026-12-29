defmodule App.ReadingTest do
  use AppWeb.ChannelCase

  alias App.{Saved, Search, Sentences}

  defp block(kind, text), do: %{"kind" => kind, "spans" => [%{"text" => text, "href" => ""}]}

  setup do: %{me: owner_id()}

  # The page divides the same way: see "a text is split where sentences end" in PageTest.elm.
  test "a text is split where sentences end, and a block of code is one" do
    assert Sentences.of(block("p", "One, e.g. this. Two? Three")) ==
             ["One, e.g. this.", "Two?", "Three"]

    assert Sentences.of(block("code", "a. B. c")) == ["a. B. c"]
  end

  test "the words of a place: its sentence alone, a long one cut between words" do
    blocks = [block("p", "One. Two. Three."), block("code", "  a\n  b")]

    assert Sentences.around(blocks, 0, 1) == %{
             "sentence" => "Two.",
             "cut" => false,
             "code" => false
           }

    assert %{"code" => true, "sentence" => "  a\n  b"} = Sentences.around(blocks, 1, 0)
    assert Sentences.around(blocks, 0, 3) == nil
    assert Sentences.around(blocks, nil, 0) == nil

    long = [block("p", String.duplicate("word ", 200))]
    assert %{"cut" => true, "sentence" => sentence} = Sentences.around(long, 0, 0)
    assert sentence == String.trim(String.duplicate("word ", 140))
  end

  test "a page that is read to the end keeps the words of its place", %{me: me} do
    {:ok, %{id: id}} = Saved.paste(me, "Soup", "Chop. Then wait.")
    :ok = Saved.progress(me, id, 500, 0, 1)
    :ok = Saved.progress(me, id, 1000)

    assert [%{progress: 1000, place_block: nil, around: %{"sentence" => "Then wait."}}] =
             Saved.list(me)

    # A percentage without a sentence is not said to be at the one from before.
    :ok = Saved.progress(me, id, 300)
    assert [%{around: nil}] = Saved.list(me)
  end

  test "a highlight says how far in the text it is", %{me: me} do
    {:ok, %{id: id}} = Saved.paste(me, "Soup", "Chop. Then wait.")

    mark = %{"saved_id" => id, "block" => 0, "first" => 1, "last" => 1, "note" => ""}
    {:ok, _} = App.Highlight.mark(me, Map.put(mark, "quote", "Then wait."))

    assert [%{at: 333}] = App.Highlight.list(me)
  end

  test "the sentence with every word of a search comes first", %{me: me} do
    text = String.duplicate("A leek. ", 6) <> "Soup. A leek makes soup."
    {:ok, _} = Saved.paste(me, "Leeks", text)

    assert %{results: [%{sentences: [%{sentence: 7}, %{sentence: 0} | _], more: 3}]} =
             Search.run(me, "leek soup")
  end

  test "the place is kept as a sentence and a percentage", %{me: me} do
    {:ok, %{id: id}} = Saved.paste(me, "Soup", "Chop. Then wait.")
    assert [%{around: %{"sentence" => "Chop."}, opened_at: nil}] = Saved.list(me)

    :ok = Saved.progress(me, id, 500, 0, 1)

    assert [
             %{
               progress: 500,
               place_block: 0,
               place_sentence: 1,
               around: %{"sentence" => "Then wait."}
             }
           ] =
             Saved.list(me)

    # A sentence that the text hasn't got is not kept.
    :ok = Saved.progress(me, id, 600, 9, 0)
    assert [%{progress: 600, place_block: nil, place_sentence: nil}] = Saved.list(me)
  end

  test "a page that is saved again comes back out of the archive with all it had", %{me: me} do
    {:ok, %{id: id}} = Saved.paste(me, "Soup", "Chop. Then wait.")
    :ok = Saved.progress(me, id, 500, 0, 1)
    :ok = Saved.tag(me, id, "food")
    :ok = Saved.flag(me, id, "archived", true)

    assert {:ok, %{id: ^id, again: true}} = Saved.paste(me, "Soup", "Chop. Then wait.")
    assert [%{archived: false, progress: 500, tags: ["food"]}] = Saved.list(me)
  end

  test "opening a page to read on is noted, opening it at a passage is not", %{me: me} do
    {:ok, %{id: id}} = Saved.paste(me, "Soup", "Chop. Then wait.")

    {:ok, _, socket} =
      subscribe_and_join(socket(AppWeb.UserSocket, nil, %{owner_id: me}), "page:#{me}")

    ref = push(socket, "page:open", %{"id" => id, "jump" => true})
    assert_reply ref, :ok, _
    assert [%{opened_at: nil}] = Saved.list(me)

    ref = push(socket, "page:read", %{"id" => id})
    assert_reply ref, :ok, _
    assert [%{opened_at: %DateTime{} = read_on}] = Saved.list(me)

    ref = push(socket, "page:open", %{"id" => id})
    assert_reply ref, :ok, _
    assert [%{opened_at: opened}] = Saved.list(me)
    assert DateTime.compare(opened, read_on) == :gt
  end

  test "a search shows five sentences of a page and says how many more there are", %{me: me} do
    {:ok, _} = Saved.paste(me, "Leeks", String.duplicate("A leek. ", 7))

    assert %{results: [%{sentences: sentences, more: 2}]} = Search.run(me, "leek")
    assert Enum.map(sentences, &{&1.block, &1.sentence}) == for(n <- 0..4, do: {0, n})
  end

  test "both forms of a quotation mark are the same in a search", %{me: me} do
    {:ok, _} = Saved.paste(me, "Marks", "It’s a “ladle” and it's \"deep\".")

    for query <- ["it's", "it’s", ~s("ladle"), "“ladle”", "“deep”"] do
      assert %{total: 1, results: [%{sentences: [%{parts: parts}]}]} = Search.run(me, query)
      assert Enum.any?(parts, & &1.found), query
    end
  end

  test "a very long sentence is cut around the word that was found", %{me: me} do
    text = String.duplicate("and ", 200) <> "ladle " <> String.duplicate("and ", 200)
    {:ok, _} = Saved.paste(me, "Long", text)

    assert %{results: [%{sentences: [%{cut: true, parts: parts}]}]} = Search.run(me, "ladle")
    shown = Enum.map_join(parts, & &1.text)
    assert shown =~ "ladle"
    assert String.length(shown) <= 242
  end
end
