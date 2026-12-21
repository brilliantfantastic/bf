# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs
#
# Inside the script, you can read and write to any of your
# repositories directly:
#
#     BrilliantFantastic.Repo.insert!(%BrilliantFantastic.SomeSchema{})
#
# We recommend using the bang functions (`insert!`, `update!`
# and so on) as they will fail if something goes wrong.

# Load the Bluesky backfill that Thoughts launch with. Safe to run again.
{:ok, count} = BrilliantFantastic.Thoughts.import_backfill()
IO.puts("Imported #{count} Thoughts from the Bluesky backfill")
