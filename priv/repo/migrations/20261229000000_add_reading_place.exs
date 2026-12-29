defmodule App.Repo.Migrations.AddReadingPlace do
  use Ecto.Migration

  # The place was a percentage alone. A page from before keeps it, and gets its sentence when it is opened the next time.
  def change do
    alter table(:saved) do
      add :place_block, :integer
      add :place_sentence, :integer
      add :around, :map
      add :opened_at, :utc_datetime_usec
    end
  end
end
