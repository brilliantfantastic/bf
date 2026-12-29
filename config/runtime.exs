import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/bf start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :bf, BrilliantFantasticWeb.Endpoint, server: true
end

config :bf, BrilliantFantasticWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

# Secrets for the Bluesky and LinkedIn connections (/admin/connections).
# Read in dev too, so it can connect; when one is missing the page says so
# instead of connecting. Tests set their own in config/test.exs.
if config_env() != :test do
  config :bf, :bluesky, app_password: System.get_env("BLUESKY_APP_PASSWORD")

  config :bf, :linkedin,
    client_id: System.get_env("LINKEDIN_CLIENT_ID"),
    client_secret: System.get_env("LINKEDIN_CLIENT_SECRET")

  # The Tigris access key for the media bucket, used to copy link card
  # images there. Without it, link cards are saved without an image.
  config :bf, :media_credentials,
    access_key_id: System.get_env("TIGRIS_ACCESS_KEY_ID"),
    secret_access_key: System.get_env("TIGRIS_SECRET_ACCESS_KEY")
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  # Gigalixir's standard databases (hosts ending in .db.gigalixir.net)
  # require SSL. Postgrex checks the certificate against the system's CAs.
  config :bf, BrilliantFantastic.Repo,
    ssl: true,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :bf, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  for {key, env} <- [
        contact_to_email: "CONTACT_TO_EMAIL",
        contact_to_name: "CONTACT_TO_NAME",
        contact_from_email: "CONTACT_FROM_EMAIL"
      ],
      value = System.get_env(env) do
    config :bf, [{key, value}]
  end

  config :bf, BrilliantFantasticWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/bandit/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base,
    check_origin: [
      "https://bf.lol",
      "https://#{System.get_env("APP_NAME")}.gigalixirapp.com"
    ]

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :bf, BrilliantFantasticWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :bf, BrilliantFantasticWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # Mailer — Resend adapter. The API client (Req) is configured in
  # config/prod.exs at compile time. The contact form's `from` address is
  # CONTACT_FROM_EMAIL (default noreply@bf.lol); the bf.lol domain must be
  # verified in the Resend dashboard for that address to actually send.
  resend_api_key =
    System.get_env("RESEND_API_KEY") ||
      raise """
      environment variable RESEND_API_KEY is missing.
      Create one at https://resend.com/api-keys and set it on the prod app.
      """

  config :bf, BrilliantFantastic.Mailer,
    adapter: Swoosh.Adapters.Resend,
    api_key: resend_api_key
end
