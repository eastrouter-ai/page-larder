defmodule App.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users) do
      add :email, :text
      add :password_hash, :text
      add :role, :text, null: false
      add :session_version, :integer, null: false
    end

    create unique_index(:users, [:email])
    # One owner and one demo user, whoever asks at the same moment.
    create unique_index(:users, [:role], where: "role != 'member'")
  end
end
