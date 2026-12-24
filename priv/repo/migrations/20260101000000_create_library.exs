defmodule App.Repo.Migrations.CreateLibrary do
  use Ecto.Migration

  def change do
    create table(:saved) do
      add :owner_id, :integer, null: false
      add :url, :text, null: false
      add :title, :text, null: false
      add :site, :text, null: false
      add :published, :text, null: false
      add :blocks, {:array, :map}, null: false
      add :words, :integer, null: false
      add :progress, :integer, null: false, default: 0
      add :read, :boolean, null: false, default: false
      add :favourite, :boolean, null: false, default: false
      add :archived, :boolean, null: false, default: false
      add :tags, {:array, :string}, null: false
      timestamps()
    end

    create index(:saved, [:owner_id])

    create table(:highlights) do
      add :owner_id, :integer, null: false
      add :saved_id, :integer, null: false
      add :block, :integer, null: false
      add :first, :integer, null: false
      add :last, :integer, null: false
      add :quote, :text, null: false
      add :note, :text, null: false
    end

    create index(:highlights, [:owner_id, :saved_id])

    create table(:prefs) do
      add :owner_id, :integer, null: false
      add :size, :string, null: false
      add :width, :string, null: false
    end

    create unique_index(:prefs, [:owner_id])
  end
end
