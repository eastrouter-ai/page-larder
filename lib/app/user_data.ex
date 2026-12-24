defmodule App.UserData do
  @moduledoc "What the app keeps for a user."

  @doc """
  Deletes all of it, just before the user is deleted. This is the only place that does it: add a line for each table
  with an `owner_id`. It can run again when the data is already gone, so nothing here may fail then. A `delete_all`
  does not.
  """
  def delete_all(user_id) do
    App.Repo.delete_all(App.Highlight.of(user_id))
    App.Repo.delete_all(App.Saved.of(user_id))
    App.Repo.delete_all(App.Prefs.of(user_id))
  end
end
