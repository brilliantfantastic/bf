defmodule BrilliantFantastic.AccountsTest do
  use BrilliantFantastic.DataCase, async: true

  import BrilliantFantastic.AccountsFixtures
  import Swoosh.TestAssertions

  alias BrilliantFantastic.Accounts
  alias BrilliantFantastic.Accounts.{User, UserToken}

  describe "deliver_sign_in_link/2" do
    test "emails a link to the admin address and creates the user the first time" do
      refute Repo.get_by(User, email: Accounts.admin_email())

      token = extract_user_token(&Accounts.deliver_sign_in_link(Accounts.admin_email(), &1))

      user = Repo.get_by!(User, email: Accounts.admin_email())
      {:ok, decoded} = Base.url_decode64(token, padding: false)
      user_token = Repo.get_by!(UserToken, token: :crypto.hash(:sha256, decoded))
      assert user_token.user_id == user.id
      assert user_token.context == "login"
    end

    test "matches the admin address regardless of case and spaces" do
      email = "  " <> String.upcase(Accounts.admin_email()) <> " "
      assert :ok = Accounts.deliver_sign_in_link(email, &"/#{&1}")
      assert_email_sent(to: Accounts.admin_email())
    end

    test "reuses the existing admin user" do
      user = user_fixture()
      :ok = Accounts.deliver_sign_in_link(Accounts.admin_email(), &"/#{&1}")
      assert Repo.aggregate(User, :count) == 1
      assert Repo.get_by!(UserToken, context: "login").user_id == user.id
    end

    test "sends nothing and creates nothing for any other address" do
      assert :ok = Accounts.deliver_sign_in_link("someone@example.com", &"/#{&1}")
      assert_no_email_sent()
      assert Repo.aggregate(User, :count) == 0
    end
  end

  describe "sign_in_by_magic_link/1" do
    test "signs in and uses up the token" do
      user = user_fixture()
      {encoded_token, hashed_token} = generate_user_magic_link_token(user)

      assert {:ok, %User{id: id}} = Accounts.sign_in_by_magic_link(encoded_token)
      assert id == user.id
      refute Repo.get_by(UserToken, token: hashed_token)
      assert {:error, :not_found} = Accounts.sign_in_by_magic_link(encoded_token)
    end

    test "rejects an expired token" do
      user = user_fixture()
      {encoded_token, hashed_token} = generate_user_magic_link_token(user)
      offset_user_token(hashed_token, -16, :minute)

      assert {:error, :not_found} = Accounts.sign_in_by_magic_link(encoded_token)
    end

    test "rejects a token for a user who is not the admin address" do
      {encoded_token, _} = generate_user_magic_link_token(other_user_fixture())
      assert {:error, :not_found} = Accounts.sign_in_by_magic_link(encoded_token)
    end

    test "rejects a malformed token" do
      assert {:error, :not_found} = Accounts.sign_in_by_magic_link("oops")
    end
  end

  describe "get_user_by_magic_link_token/1" do
    test "returns the user without using up the token" do
      user = user_fixture()
      {encoded_token, hashed_token} = generate_user_magic_link_token(user)

      assert Accounts.get_user_by_magic_link_token(encoded_token).id == user.id
      assert Repo.get_by(UserToken, token: hashed_token)
    end

    test "returns nil for an invalid token" do
      refute Accounts.get_user_by_magic_link_token("oops")
    end
  end

  describe "session tokens" do
    setup do
      %{user: user_fixture()}
    end

    test "generate_user_session_token/1 stores a session token", %{user: user} do
      token = Accounts.generate_user_session_token(user)
      assert Repo.get_by!(UserToken, token: token).context == "session"
    end

    test "get_user_by_session_token/1 returns the user while the token is valid", %{user: user} do
      token = Accounts.generate_user_session_token(user)
      assert {session_user, _inserted_at} = Accounts.get_user_by_session_token(token)
      assert session_user.id == user.id
    end

    test "get_user_by_session_token/1 expires after 60 days", %{user: user} do
      token = Accounts.generate_user_session_token(user)
      offset_user_token(token, -59, :day)
      assert Accounts.get_user_by_session_token(token)
      offset_user_token(token, -61, :day)
      refute Accounts.get_user_by_session_token(token)
    end

    test "get_user_by_session_token/1 ignores users who are not the admin address" do
      token = Accounts.generate_user_session_token(other_user_fixture())
      refute Accounts.get_user_by_session_token(token)
    end

    test "delete_user_session_token/1 removes the token", %{user: user} do
      token = Accounts.generate_user_session_token(user)
      assert Accounts.delete_user_session_token(token) == :ok
      refute Accounts.get_user_by_session_token(token)
    end
  end
end
