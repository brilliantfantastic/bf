# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :bf, :scopes,
  user: [
    default: true,
    module: BrilliantFantastic.Accounts.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :id,
    schema_table: :users,
    test_data_fixture: BrilliantFantastic.AccountsFixtures,
    test_setup_helper: :register_and_log_in_user
  ]

config :bf,
  namespace: BrilliantFantastic,
  ecto_repos: [BrilliantFantastic.Repo],
  generators: [timestamp_type: :utc_datetime],
  contact_to_email: "me@bf.lol",
  contact_to_name: "Jamie Wright",
  contact_from_email: "noreply@bf.lol",
  # The addresses that can sign in to /admin, separated by commas. Sign-in
  # requests for any other address get the same reply and send nothing.
  admin_emails: "jamie@bf.lol",
  # Shows the "Available" sign hanging under the For Hire nav link.
  # Overridden at runtime by the AVAILABLE_FOR_HIRE env var.
  available_for_hire: false,
  # Thoughts pages are routed only where this is true. Read at compile time,
  # so changing it needs a deploy.
  thoughts_enabled: true,
  media_url: "https://media.bf.lol",
  media_bucket: "media.bf.lol",
  # Private: the untouched photos an admin uploads, never served.
  media_uploads_bucket: "uploads.bf.lol",
  media_endpoint: "https://t3.storage.dev"

# Background jobs. The PG notifier talks over Erlang distribution instead of
# Postgres LISTEN/NOTIFY, so it doesn't hold one of the database's few
# connections. One `echoes` queue sends one Echo at a time. The `media`
# queue deletes deleted Thoughts' files from Tigris. Lifeline runs
# again a job the site stopped in the middle of (a restart, say), so its
# Echo is checked instead of staying `sending`. Cron runs the connection
# check, of Echoes and connections, daily at 14:00 UTC, morning in the US.
config :bf, Oban,
  repo: BrilliantFantastic.Repo,
  notifier: Oban.Notifiers.PG,
  queues: [echoes: 1, media: 1],
  plugins: [
    Oban.Plugins.Pruner,
    {Oban.Plugins.Lifeline, rescue_after: :timer.minutes(10)},
    {Oban.Plugins.Cron,
     crontab: [{"0 14 * * *", BrilliantFantastic.Thoughts.Workers.ConnectionCheck}]}
  ]

# The Bluesky account Echoes go to. The app password, and the LinkedIn
# client ID and secret, are secrets: see config/runtime.exs.
config :bf, :bluesky,
  handle: "bf.lol",
  service: "https://bsky.social"

# Whether connecting LinkedIn asks to comment (w_member_social_feed), so a
# follow-up can be a comment on the post it follows. That permission comes
# only with LinkedIn's Community Management API, which this app doesn't
# have, and asking for a permission an app lacks stops the sign-in. Off,
# follow-ups are posts of their own.
config :bf, :linkedin, comments: false

# What sends each platform's Echoes (see BrilliantFantastic.Thoughts.Publisher).
# Dev only logs them.
config :bf, :publishers, %{
  "bluesky" => BrilliantFantastic.Thoughts.Publishers.Bluesky,
  "linkedin" => BrilliantFantastic.Thoughts.Publishers.LinkedIn
}

# Configure the endpoint
config :bf, BrilliantFantasticWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: BrilliantFantasticWeb.ErrorHTML, json: BrilliantFantasticWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: BrilliantFantastic.PubSub,
  live_view: [signing_salt: "mmoOryrN"]

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :bf, BrilliantFantastic.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  bf: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.12",
  bf: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
