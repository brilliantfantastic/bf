import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :bf, BrilliantFantastic.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  port: String.to_integer(System.get_env("DATABASE_PORT") || "5432"),
  database: "bf_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :bf, BrilliantFantasticWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "JqyionP0j5VFwmcVGMMFiStg9O0X+ieRpBNWVbMPRRG69Pw1GkmMu8hp43i7O1gr",
  server: false

# Jobs are only inserted in tests; run them with Oban.Testing helpers.
config :bf, Oban, testing: :manual

# In test we don't send emails
config :bf, BrilliantFantastic.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Point the photo registry at the test manifest so production photos don't
# pollute the registry and test-fixture photos don't appear in production.
config :bf, :photos_manifest, Path.expand("../test/fixtures/photos.manifest", __DIR__)

# Stub Tigris's HTTP calls (see BrilliantFantastic.Media.Tigris)
config :bf, :tigris_req_options, plug: {Req.Test, BrilliantFantastic.Media.Tigris}, retry: false

config :bf, :media_credentials, access_key_id: "test-key", secret_access_key: "test-secret"

# Stub the pages and images link cards are made from
# (see BrilliantFantastic.Thoughts.LinkPreview)
config :bf, :link_preview_req_options,
  plug: {Req.Test, BrilliantFantastic.Thoughts.LinkPreview},
  retry: false

# Stub the Bluesky and LinkedIn calls (see BrilliantFantastic.Connections)
config :bf, :bluesky, app_password: "test-app-password"
config :bf, :linkedin, client_id: "test-client-id", client_secret: "test-client-secret"

config :bf, :at_proto_req_options,
  plug: {Req.Test, BrilliantFantastic.Connections.AtProto},
  retry: false

# Stub the images and posters a Bluesky import downloads
# (see BrilliantFantastic.Thoughts.Import.Bluesky)
config :bf, :bluesky_import_req_options,
  plug: {Req.Test, BrilliantFantastic.Thoughts.Import.Bluesky},
  retry: false

# Stub downloads from the media bucket (see BrilliantFantastic.Media)
config :bf, :media_req_options,
  plug: {Req.Test, BrilliantFantastic.Media},
  retry: false

# Don't wait between checks on a LinkedIn image's processing.
config :bf, :linkedin_image_check_interval, 0

config :bf, :linkedin_req_options,
  plug: {Req.Test, BrilliantFantastic.Connections.LinkedIn},
  retry: false
