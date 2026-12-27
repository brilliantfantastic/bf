defmodule BrilliantFantastic.Accounts.AdminEmailsTest do
  # Changes :admin_emails for the whole app, so it can't run alongside others.
  use BrilliantFantastic.DataCase, async: false

  import Swoosh.TestAssertions

  alias BrilliantFantastic.Accounts

  setup do
    original = Application.fetch_env!(:bf, :admin_emails)
    Application.put_env(:bf, :admin_emails, " Jamie@bf.lol, other@bf.lol ,, ")
    on_exit(fn -> Application.put_env(:bf, :admin_emails, original) end)
  end

  test "reads a comma-separated list, trimmed and lowercased" do
    assert Accounts.admin_emails() == ["jamie@bf.lol", "other@bf.lol"]
  end

  test "any listed address can sign in, and gets its own user" do
    assert Accounts.admin_email?("OTHER@bf.lol")
    refute Accounts.admin_email?("someone@example.com")

    :ok = Accounts.deliver_sign_in_link("other@bf.lol", &"/#{&1}")
    :ok = Accounts.deliver_sign_in_link("jamie@bf.lol", &"/#{&1}")

    assert_email_sent(to: "other@bf.lol")
    assert_email_sent(to: "jamie@bf.lol")
    assert Repo.aggregate(Accounts.User, :count) == 2
  end
end
