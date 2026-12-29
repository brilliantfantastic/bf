defmodule BrilliantFantastic.Connections.Notifier do
  @moduledoc """
  Emails the admins when a connection needs them: LinkedIn's token is about
  to expire, or Bluesky can't be signed in to. Sent by the connection
  check (`BrilliantFantastic.Thoughts.Workers.ConnectionCheck`).
  """
  use BrilliantFantasticWeb, :verified_routes

  import Swoosh.Email

  alias BrilliantFantastic.{Accounts, Mailer}

  @doc """
  Says LinkedIn's token expires in `days` days (today, when zero).
  """
  @spec deliver_linkedin_expiring(non_neg_integer()) :: {:ok, term()} | {:error, term()}
  def deliver_linkedin_expiring(days) do
    deliver("LinkedIn disconnects #{when_text(days)}", """
    The site's LinkedIn connection expires #{when_text(days)}. After that,
    Thoughts stop echoing to LinkedIn until it's reconnected.
    """)
  end

  @doc "Says LinkedIn's token has expired, or can't be read."
  @spec deliver_linkedin_expired() :: {:ok, term()} | {:error, term()}
  def deliver_linkedin_expired do
    deliver("LinkedIn is disconnected", """
    The site's LinkedIn connection has expired, so Thoughts no longer echo to
    LinkedIn.
    """)
  end

  @doc "Says Bluesky can't be signed in to."
  @spec deliver_bluesky_broken() :: {:ok, term()} | {:error, term()}
  def deliver_bluesky_broken do
    deliver("Bluesky is disconnected", """
    The site can't sign in to Bluesky, so Thoughts no longer echo there. The
    app password may have been revoked or changed.
    """)
  end

  defp deliver(subject, body) do
    new()
    |> to(Accounts.admin_emails())
    |> from({"Brilliant Fantastic", Application.get_env(:bf, :contact_from_email)})
    |> subject(subject)
    |> text_body("""
    #{body}
    Reconnect it here:

    #{url(~p"/admin/connections")}
    """)
    |> Mailer.deliver()
  end

  defp when_text(0), do: "today"
  defp when_text(1), do: "tomorrow"
  defp when_text(days), do: "in #{days} days"
end
