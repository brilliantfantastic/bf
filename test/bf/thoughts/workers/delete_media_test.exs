defmodule BrilliantFantastic.Thoughts.Workers.DeleteMediaTest do
  use BrilliantFantastic.DataCase, async: true
  use Oban.Testing, repo: BrilliantFantastic.Repo

  import BrilliantFantastic.ThoughtsFixtures

  alias BrilliantFantastic.Media.Tigris
  alias BrilliantFantastic.Thoughts
  alias BrilliantFantastic.Thoughts.Workers

  @photo "thoughts/photos/0b7f3c2e-6a4d-4e8f-9a1b-2c3d4e5f6a7b.jpg"
  @original "thoughts/photos/0b7f3c2e-6a4d-4e8f-9a1b-2c3d4e5f6a7b/original.jpg"
  @card "thoughts/cards/abc123.webp"

  # Stubs Tigris: every DELETE is sent to the test as {:deleted, path},
  # and answered with `status`.
  defp stub_deletes(status \\ 204) do
    test = self()

    Req.Test.stub(Tigris, fn conn ->
      assert conn.method == "DELETE"
      send(test, {:deleted, conn.request_path})
      Plug.Conn.send_resp(conn, status, "")
    end)
  end

  defp run(keys), do: perform_job(Workers.DeleteMedia, %{keys: keys})

  defp deleted do
    receive do
      {:deleted, path} -> [path | deleted()]
    after
      0 -> []
    end
  end

  test "deletes a photo from the media bucket, and its original from the uploads bucket" do
    stub_deletes()

    assert run([@photo]) == :ok

    assert Enum.sort(deleted()) ==
             Enum.sort(["/media.bf.lol/#{@photo}", "/uploads.bf.lol/#{@original}"])
  end

  test "deletes a card image, a video and its poster from the media bucket only" do
    stub_deletes()
    keys = [@card, "thoughts/9-video.mp4", "thoughts/9-poster.webp"]

    assert run(keys) == :ok

    assert Enum.sort(deleted()) == Enum.sort(Enum.map(keys, &"/media.bf.lol/#{&1}"))
  end

  test "takes a key that's already gone as deleted" do
    stub_deletes(404)
    assert run([@photo]) == :ok
  end

  test "skips a card image a live Thought still uses" do
    stub_deletes()
    thought_fixture(%{link_card: %{url: "https://example.com", image_key: @card}})

    assert run([@card, "thoughts/cards/other.webp"]) == :ok

    assert deleted() == ["/media.bf.lol/thoughts/cards/other.webp"]
  end

  test "deletes a card image only deleted Thoughts use" do
    stub_deletes()

    %{link_card: %{url: "https://example.com", image_key: @card}}
    |> thought_fixture()
    |> Ecto.Changeset.change(deleted_at: ~U[2026-12-20 09:00:00Z])
    |> Repo.update!()

    assert run([@card]) == :ok
    assert deleted() == ["/media.bf.lol/#{@card}"]
  end

  test "skips a photo, video or poster a live Thought still uses" do
    stub_deletes()

    thought_fixture(%{
      images: [%{key: @photo}],
      video: %{key: "thoughts/9-video.mp4", poster_key: "thoughts/9-poster.webp"}
    })

    assert run([@photo, "thoughts/9-video.mp4", "thoughts/9-poster.webp"]) == :ok
    assert deleted() == []
  end

  test "skips a photo or card image a draft still uses" do
    stub_deletes()

    {:ok, _draft} =
      Thoughts.save_draft(nil, %{
        images: [%{key: @photo}],
        link_card: %{url: "https://example.com", image_key: @card}
      })

    assert run([@photo, @card]) == :ok
    assert deleted() == []
  end

  test "a failure is an error, so the job is tried again" do
    Req.Test.stub(Tigris, &Plug.Conn.send_resp(&1, 500, "oops"))

    assert {:error, %{@card => {:http, 500, "oops"}}} = run([@card])
  end
end
