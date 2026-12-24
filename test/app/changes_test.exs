defmodule App.ChangesTest do
  use ExUnit.Case, async: true

  alias App.Changes

  # Owners no other test uses, because these run beside them.
  test "a change reaches everyone who listens to its owner, and nobody else" do
    Changes.subscribe(9001)
    Changes.tell(9002, "note:added", %{id: 1})
    Changes.tell(9001, "note:added", %{id: 2})

    assert_receive {:changed, "note:added", %{id: 2}}
    refute_received {:changed, _, _}
  end

  test "channels use App.Changes for what every tab should see" do
    for file <- Path.wildcard("lib/app_web/channels/**/*.ex") do
      # Calls only: comments and texts may mention them.
      calls = ~r/^(?:[^#\n]|#\{)*\b(?:broadcast(?:_from)?!?\(|intercept\s*\(?\s*\[)/m

      if File.read!(file) =~ calls do
        flunk("""
        #{file} uses broadcast or intercept. Use App.Changes.tell(owner_id, event, payload) instead:
        a page that is just joining can miss a broadcast.
        """)
      end
    end
  end
end
