defmodule BrilliantFantasticWeb.EchoPreviewsTest do
  use ExUnit.Case, async: true

  alias BrilliantFantasticWeb.EchoPreviews

  describe "fold/1" do
    test "shows a short post whole" do
      assert EchoPreviews.fold("Short and sweet.") == {"Short and sweet.", nil}
    end

    test "folds after three lines" do
      assert EchoPreviews.fold("One\nTwo\nThree\nFour") == {"One\nTwo\nThree", "\nFour"}
    end

    test "folds a long line at a word, near 210 characters" do
      text = String.duplicate("word ", 60)
      {shown, rest} = EchoPreviews.fold(text)

      assert String.length(shown) <= 210
      assert String.ends_with?(shown, "word")
      assert shown <> rest == text
    end

    test "shows it whole when all that's left is space" do
      assert EchoPreviews.fold("One\nTwo\nThree\n\n") == {"One\nTwo\nThree\n\n", nil}
    end
  end
end
