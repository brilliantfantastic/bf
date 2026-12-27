defmodule BrilliantFantastic.Thoughts.EchoTest do
  use BrilliantFantastic.DataCase, async: true

  alias BrilliantFantastic.Thoughts.Echo

  test "a new Echo starts pending, with no URL yet" do
    changeset = Echo.changeset(%Echo{}, %{platform: "Bluesky"})
    assert changeset.valid?
    assert Ecto.Changeset.get_field(changeset, :state) == :pending
  end

  test "a published Echo needs a URL" do
    changeset = Echo.changeset(%Echo{}, %{platform: "Bluesky", state: :published})
    assert %{url: ["can't be blank"]} = errors_on(changeset)
  end

  test "keeps a Bluesky thread's posts as parts" do
    changeset =
      Echo.changeset(%Echo{}, %{
        platform: "Bluesky",
        parts: [%{key: "3a", uri: "at://did:plc:x/app.bsky.feed.post/3a"}, %{key: "3b"}]
      })

    assert changeset.valid?
    assert [%{key: "3a"}, %{key: "3b"}] = Ecto.Changeset.get_embed(changeset, :parts, :struct)
  end

  test "rejects an unknown state" do
    changeset = Echo.changeset(%Echo{}, %{platform: "Bluesky", state: "posted"})
    assert %{state: ["is invalid"]} = errors_on(changeset)
  end
end
