defmodule App.MigrationTest do
  # A database of its own, in a file of its own: the one of the other tests is not touched.
  use ExUnit.Case

  alias App.{Repo, Saved}

  # Outside the project, and gone afterwards: a database is nothing to keep beside the code.
  setup do
    dir =
      Path.join(System.tmp_dir!(), "page-larder-migration-#{System.unique_integer([:positive])}")

    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    %{dir: dir}
  end

  test "what was stored before the reading place got its sentence is kept", %{dir: dir} do
    {:ok, repo} =
      Repo.start_link(
        name: nil,
        database: Path.join(dir, "old.db"),
        pool: DBConnection.ConnectionPool,
        pool_size: 2,
        journal_mode: :memory
      )

    Repo.put_dynamic_repo(repo)
    # The migrations are loaded once more, as `mix test` has run them already.
    before = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)
    on_exit(fn -> Code.put_compiler_option(:ignore_module_conflict, before) end)
    path = Ecto.Migrator.migrations_path(Repo)
    migrate = &Ecto.Migrator.run(Repo, path, :up, [dynamic_repo: repo, log: false] ++ &1)
    migrate.(to: 20_260_101_000_000)

    blocks = Jason.encode!([%{kind: "p", spans: [%{text: "One. Two.", href: ""}]}])

    for {id, progress} <- [{1, 0}, {2, 400}] do
      Repo.query!(
        """
        INSERT INTO saved (id, owner_id, url, title, site, published, blocks, words, progress, read, favourite,
          archived, tags, inserted_at, updated_at)
        VALUES (?1, 7, '', 'Old', 'Pasted text', '', ?2, 2, ?3, 0, 1, 0, '["soup"]',
          '2026-01-01T00:00:00', '2026-01-01T00:00:00')
        """,
        [id, blocks, progress]
      )
    end

    migrate.(to: 20_261_229_000_000)

    # What the version before stored of a place, with the sentences around it.
    old = Jason.encode!(%{sentence: "Two.", cut: false, before: "One.", after: [], next: []})

    Repo.query!(
      """
      INSERT INTO saved (id, owner_id, url, title, site, published, blocks, words, progress, read, favourite,
        archived, tags, inserted_at, updated_at, place_block, place_sentence, around)
      VALUES (3, 8, '', 'Newer', 'Pasted text', '', ?1, 2, 500, 0, 0, 0, '[]',
        '2026-06-01T00:00:00', '2026-06-01T00:00:00', 0, 1, ?2)
      """,
      [blocks, old]
    )

    migrate.(all: true)

    assert [%{progress: 500, place_sentence: 1, around: around}] = Saved.list(8)
    assert around == %{"sentence" => "Two.", "cut" => false, "code" => false}

    assert [unread, begun] = Saved.list(7)
    assert %{progress: 0, favourite: true, tags: ["soup"], saved_on: "2026-01-01"} = unread
    assert %{"sentence" => "One."} = unread.around
    # A percentage alone stays alone until the page is opened.
    assert %{progress: 400, around: nil, place_block: nil, place_sentence: nil} = begun

    assert :ok = Saved.progress(7, 2, 400, 0, 1)

    assert %{progress: 400, place_sentence: 1, around: %{"sentence" => "Two."}} =
             Saved.get(7, 2)
  end
end
