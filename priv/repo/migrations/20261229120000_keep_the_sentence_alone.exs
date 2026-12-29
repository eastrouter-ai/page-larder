defmodule App.Repo.Migrations.KeepTheSentenceAlone do
  use Ecto.Migration

  # The library showed the sentences around a place; now it shows the sentence alone, more of a long one, and has to
  # know whether it is code. What is stored is made anew from the text and the place. A percentage without a sentence
  # gets no words.
  def up do
    %{rows: ids} = repo().query!("SELECT id FROM saved")

    for [id] <- ids do
      %{rows: [[blocks, progress, block, number]]} =
        repo().query!(
          "SELECT blocks, progress, place_block, place_sentence FROM saved WHERE id = ?1",
          [id]
        )

      blocks = Jason.decode!(blocks)

      around =
        cond do
          block && number -> App.Sentences.around(blocks, block, number)
          progress == 0 -> App.Sentences.around(blocks, 0, 0)
          true -> nil
        end

      repo().query!("UPDATE saved SET around = ?1 WHERE id = ?2", [
        around && Jason.encode!(around),
        id
      ])
    end
  end

  # The words before the change can be made again by the version before it, as places are kept.
  def down, do: :ok
end
