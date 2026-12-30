defmodule BrilliantFantastic.Thoughts.PhotoTest do
  use ExUnit.Case, async: true

  alias BrilliantFantastic.Media.Tigris
  alias BrilliantFantastic.Thoughts.Photo
  alias Vix.Vips.Image, as: VipsImage
  alias Vix.Vips.MutableImage
  alias Vix.Vips.Operation

  # A JPEG the way a phone writes one: GPS position in its EXIF, and an
  # orientation tag saying it's on its side.
  defp phone_jpeg(width \\ 64, height \\ 48) do
    {:ok, image} = Image.new(width, height, color: :red)

    {:ok, image} =
      VipsImage.mutate(image, fn mutable ->
        for {field, value} <- [
              {"exif-ifd3-GPSLatitudeRef", "N"},
              {"exif-ifd3-GPSLatitude", "51/1 30/1 0/1"},
              {"exif-ifd3-GPSLongitudeRef", "W"},
              {"exif-ifd3-GPSLongitude", "0/1 7/1 0/1"},
              {"exif-ifd0-Make", "Apple"}
            ] do
          :ok = MutableImage.set(mutable, field, :gchararray, value)
        end

        :ok = MutableImage.set(mutable, "orientation", :gint, 6)
      end)

    {:ok, jpeg} = Image.write(image, :memory, suffix: ".jpg")
    jpeg
  end

  describe "process/1" do
    test "the fixture carries GPS data, so the tests below mean something" do
      assert {:ok, [_ | _] = findings} = Image.Privacy.scan(phone_jpeg())
      assert Enum.any?(findings, &(&1.kind == :location))
    end

    test "leaves no GPS data or other metadata in the JPEG" do
      assert {:ok, %{jpeg: jpeg}} = Photo.process(phone_jpeg())

      assert Image.Privacy.scan(jpeg) == {:ok, []}
      assert {:ok, image} = Image.from_binary(jpeg)
      assert {:error, _no_exif} = Image.exif(image)
    end

    test "turns the photo upright before the orientation tag goes" do
      assert {:ok, %{jpeg: jpeg, width: 48, height: 64}} = Photo.process(phone_jpeg(64, 48))

      {:ok, image} = Image.from_binary(jpeg)
      assert {Image.width(image), Image.height(image)} == {48, 64}
    end

    test "fits a large photo within 2048 pixels on its longer side" do
      {:ok, image} = Image.new(4000, 3000, color: :blue)
      {:ok, jpeg} = Image.write(image, :memory, suffix: ".jpg")

      assert {:ok, %{width: 2048, height: 1536}} = Photo.process(jpeg)
    end

    test "leaves a small photo its size" do
      {:ok, image} = Image.new(800, 600, color: :blue)
      {:ok, jpeg} = Image.write(image, :memory, suffix: ".jpg")

      assert {:ok, %{width: 800, height: 600}} = Photo.process(jpeg)
    end

    test "rejects a file that isn't an image" do
      assert Photo.process("not a photo") == {:error, :unreadable}
    end

    test "rejects a JPEG that's cut short" do
      jpeg = phone_jpeg()
      assert Photo.process(binary_part(jpeg, 0, div(byte_size(jpeg), 3))) == {:error, :unreadable}
    end
  end

  describe "fit/2" do
    # Noise doesn't compress, so it makes a big JPEG.
    defp noisy_jpeg(width, height) do
      {:ok, noise} = Operation.gaussnoise(width, height, sigma: 80.0)
      {:ok, jpeg} = Image.write(noise, :memory, suffix: ".jpg", quality: 95)
      jpeg
    end

    test "leaves a JPEG that fits as it is" do
      jpeg = phone_jpeg()
      assert Photo.fit(jpeg, 1_000_000) == {:ok, jpeg}
    end

    test "makes a big JPEG small enough, the same way each time" do
      jpeg = noisy_jpeg(2048, 1536)
      assert byte_size(jpeg) > 1_000_000

      assert {:ok, smaller} = Photo.fit(jpeg, 1_000_000)
      assert byte_size(smaller) <= 1_000_000
      assert Photo.fit(jpeg, 1_000_000) == {:ok, smaller}
    end

    test "gives up when even the smallest step is too big" do
      assert Photo.fit(noisy_jpeg(2048, 1536), 1_000) == {:error, :too_large}
    end
  end

  describe "store/1" do
    test "keeps the original private and puts the stripped JPEG in the media bucket" do
      test = self()

      Req.Test.stub(Tigris, fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(test, {:put, conn.request_path, body})
        Plug.Conn.send_resp(conn, 200, "")
      end)

      original = phone_jpeg()

      assert {:ok, %{key: "thoughts/photos/" <> name = key, width: 48, height: 64}} =
               Photo.store(original)

      assert [uuid, "jpg"] = String.split(name, ".")
      assert {:ok, _} = Ecto.UUID.cast(uuid)

      assert_received {:put, "/uploads.bf.lol/thoughts/photos/" <> original_name, ^original}
      assert original_name == "#{uuid}/original.jpg"

      assert_received {:put, "/media.bf.lol/" <> ^key, public}
      assert Image.Privacy.scan(public) == {:ok, []}
    end

    test "stores nothing when the photo can't be read" do
      Req.Test.stub(Tigris, fn _conn -> flunk("no upload expected") end)

      assert Photo.store("not a photo") == {:error, :unreadable}
    end

    test "reports a failed upload" do
      Req.Test.stub(Tigris, &Plug.Conn.send_resp(&1, 403, "denied"))

      assert {:error, {:http, 403, "denied"}} = Photo.store(phone_jpeg())
    end
  end
end
