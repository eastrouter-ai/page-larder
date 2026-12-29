defmodule App.Prefs do
  @moduledoc "How an owner likes to read."
  use Ecto.Schema
  import Ecto.Query

  alias App.{Changes, Repo}

  @sizes ~w(small medium large)
  @widths ~w(narrow medium wide)

  @derive {Jason.Encoder, only: [:size, :width]}
  schema "prefs" do
    field :owner_id, :integer
    field :size, :string, default: "medium"
    field :width, :string, default: "medium"
  end

  def of(owner_id), do: from(p in App.Prefs, where: p.owner_id == ^owner_id)

  def get(owner_id), do: Repo.one(of(owner_id)) || %App.Prefs{owner_id: owner_id}

  def set(owner_id, size, width) when size in @sizes and width in @widths do
    prefs =
      get(owner_id) |> Ecto.Changeset.change(size: size, width: width) |> Repo.insert_or_update!()

    Changes.tell(owner_id, "prefs:saved", prefs)
  end

  def set(_owner_id, _size, _width),
    do: {:error, "There is no such setting. Choose one of those shown."}
end
