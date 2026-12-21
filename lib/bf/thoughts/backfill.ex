defmodule BrilliantFantastic.Thoughts.Backfill do
  @moduledoc """
  Jamie's Bluesky posts from May to December 2026, which Thoughts launch with.
  `BrilliantFantastic.Thoughts.import_backfill/0` loads them into the database.

  Generated once from Bluesky's public API for `bf.lol`, keeping Jamie's own
  posts and leaving out reposts and replies to other people. A reply to one
  of Jamie's own posts becomes a follow-up (`follows` is the number of the
  Thought it follows). Shortened links have their full address put back, and
  a quote post carries the post it quotes. A link's preview is the link card
  Bluesky made for the post.

  Media is referred to by key. The files were copied from Bluesky to the
  media bucket (see `BrilliantFantastic.Media`).
  """

  @doc "The backfilled Thoughts' attributes, newest first."
  @spec all() :: [map()]
  def all do
    [
      %{
        number: 67,
        published_at: ~U[2026-12-14 22:09:09Z],
        body: "Finally built out my `README` on GitHub.\n\nhttps://github.com/jwright",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3n4nx7cibhs2y",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3n4nx7cibhs2y"
          }
        ]
      },
      %{
        number: 66,
        published_at: ~U[2026-12-09 01:05:56Z],
        body:
          "Looks dope.\n\nThat Robert is not having trouble finding work.\n\nhttps://www.youtube.com/watch?v=XR0zx5NUu-I",
        link_card: %{
          url: "https://www.youtube.com/watch?v=XR0zx5NUu-I",
          title: "The Take | Official Teaser | Netflix",
          description: "YouTube video by Netflix",
          image_key: "thoughts/66-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3n476bunotc2t",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3n476bunotc2t"
          }
        ]
      },
      %{
        number: 65,
        published_at: ~U[2026-12-04 07:32:18Z],
        body: "Good thing I never ever use this “DoorDash” thing",
        quote: %{
          url: "https://bsky.app/profile/cnn.com/post/3n3t7qoalag2t",
          name: "CNN",
          handle: "cnn.com",
          published_at: ~U[2026-12-04 07:00:09Z],
          text:
            "DoorDash revealed that apparent hackers recently used “AI tools” to access customer data, including home addresses and contact details, of its users across the US, Canada, Australia and New Zealand. https://cnn.it/4kMC0Ax",
          avatar_key: "thoughts/avatars/cnn.com.webp",
          image_key: "thoughts/65-quote.webp",
          image_alt: "From the post by CNN",
          video: false
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3n3tbk5blgk2c",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3n3tbk5blgk2c"
          }
        ]
      },
      %{
        number: 64,
        published_at: ~U[2026-12-01 18:30:05Z],
        body:
          "November playlist\n\nhttps://open.spotify.com/playlist/2BHuHeEqJCYIggahncpfau?si=85d47389224e4e38",
        link_card: %{
          url: "https://open.spotify.com/playlist/2BHuHeEqJCYIggahncpfau",
          title: "November 2026 Invigorate from jwright",
          description: "Mixtape: November 2026",
          image_key: "thoughts/64-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3n3muvmikap2g",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3n3muvmikap2g"
          }
        ]
      },
      %{
        number: 63,
        published_at: ~U[2026-11-18 03:14:56Z],
        body: "Looks dope. I can't wait to try.\n\nhttps://www.youtube.com/watch?v=jEyNOYqQ6Jw",
        link_card: %{
          url: "https://www.youtube.com/watch?v=jEyNOYqQ6Jw",
          title: "IconSwapper: An Icon Studio for Your Dock",
          description: "YouTube video by Michael Flarup",
          image_key: "thoughts/63-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3n2klp7cs222a",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3n2klp7cs222a"
          }
        ]
      },
      %{
        number: 62,
        published_at: ~U[2026-11-11 23:26:55Z],
        body:
          "This may be my favorite slide deck design I made to date. Coming soon to an @exmexconf.bsky.social near you.",
        images: [
          %{
            key: "thoughts/62-1.webp",
            alt:
              "Screenshot of the initial slide for a new talk I am giving at ExMex. A conference for Elixir enthusiasts.\n\nThis is an image of a common 'computer room' from the 1990s."
          }
        ],
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3n2345xd6l22n",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3n2345xd6l22n"
          }
        ]
      },
      %{
        number: 61,
        published_at: ~U[2026-11-03 05:00:49Z],
        body:
          "A little movie trick in #slack with, well, moving pictures over several `views.publish` API calls.",
        video: %{
          key: "thoughts/61.mp4",
          poster_key: "thoughts/61-1.webp",
          alt: "An MP4 of the Tatsu App Home empty state which displays a movie effect."
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mzf2mqf4f22k",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mzf2mqf4f22k"
          }
        ]
      },
      %{
        number: 60,
        published_at: ~U[2026-11-02 01:38:26Z],
        body:
          "October playlist.\n\nhttps://open.spotify.com/playlist/2rxb6iIZwliJhP7lFn2eq9?si=3ad02a710d6b47b3",
        link_card: %{
          url: "https://open.spotify.com/playlist/2rxb6iIZwliJhP7lFn2eq9?si=3ad02a710d6b47b3",
          title: "October 2026 Stupor from jwright",
          description: "Mixtape: October 2026",
          image_key: "thoughts/60-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mzc6twqe3c2a",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mzc6twqe3c2a"
          }
        ]
      },
      %{
        number: 59,
        published_at: ~U[2026-10-22 04:19:16Z],
        body:
          "You should come to ExMex if you are interested in learning from some real hoomuns.\n\nI am speaking right after the keynote from @jeg2.me *gulp*.\n\n💰 Use promo code SmokeSignal for $50 off. 💰\n\nhttps://exmexconf.com/#tickets",
        link_card: %{
          url: "https://exmexconf.com/#tickets",
          title: "ExMex 2026",
          description:
            "Two days. One track. All Elixir. Join us November 12-13th, 2026 in Austin, TX for an Elixir conference with a little Austin flair.",
          image_key: "thoughts/59-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mygspfhvvs2f",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mygspfhvvs2f"
          }
        ]
      },
      %{
        number: 58,
        published_at: ~U[2026-10-19 21:19:27Z],
        body: "the best deskmat?",
        images: [%{key: "thoughts/58-1.webp", alt: "Photo posted to Bluesky"}],
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3myb2cukflk23",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3myb2cukflk23"
          }
        ]
      },
      %{
        number: 57,
        published_at: ~U[2026-10-19 16:51:44Z],
        body:
          "Japan - \"Handy Game Machine\"\nUSA - \"Compact Video Game System\"\n\nGod - Japan is so much cooler.\n\nSource: https://fontsinuse.com/uses/60930/game-boy-logo-console-and-packaging",
        images: [
          %{
            key: "thoughts/57-1.webp",
            alt:
              "Screenshot from article showing box art for both Japan and USA for Gameboy release."
          }
        ],
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3myale5a4ac2w",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3myale5a4ac2w"
          }
        ]
      },
      %{
        number: 56,
        published_at: ~U[2026-10-17 04:14:06Z],
        body: "deemed dope.\n\n3.9/5 🇳🇴s",
        quote: %{
          url: "https://bsky.app/profile/github.com/post/3mxzdsy5onm2n",
          name: "GitHub",
          handle: "github.com",
          published_at: ~U[2026-10-16 19:48:14Z],
          text:
            "What's in your conference bag? \n\nGrab a #GitHubUniverse pass to join us in-person October 28-29 or sign up to join us virtually ⬇️\nhttps://githubuniverse.com/?utm_source=Bluesky&utm_medium=Social&utm_campaign=bag_respost",
          avatar_key: "thoughts/avatars/github.com.webp",
          image_key: "thoughts/56-quote.webp",
          image_alt: "From the post by GitHub",
          video: true
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3my2a3kwcu223",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3my2a3kwcu223"
          }
        ]
      },
      %{
        number: 55,
        published_at: ~U[2026-10-17 03:53:53Z],
        body:
          "I feel like most dudes won’t get the point of that movie. 🌹\n\nSo good on so many levels. Don’t look at the length. Go in blind. #somanylevels\n\nHashtag youseeeverything",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3my26xfuct223",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3my26xfuct223"
          }
        ]
      },
      %{
        number: 54,
        published_at: ~U[2026-10-16 15:12:20Z],
        body: "Handsome boi got a cut today.",
        images: [%{key: "thoughts/54-1.webp", alt: "My dog Chewie looking like a handsome boi"}],
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mxyufngvvc2o",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mxyufngvvc2o"
          }
        ]
      },
      %{
        number: 53,
        published_at: ~U[2026-10-16 15:06:47Z],
        body:
          "I’ve had this same shape phone more or less for 20 years. I’m kinda giddy about this overpriced thing I bought today",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mxyu3pi54k2o",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mxyu3pi54k2o"
          }
        ]
      },
      %{
        number: 52,
        published_at: ~U[2026-10-16 14:00:36Z],
        body:
          "Crazy town.\n\nhttps://m.youtube.com/watch?si=uPcOFQqtFqm1ZQZX&ref=simplebits.com&v=yOzqF7EuXN0&feature=youtu.be",
        link_card: %{
          url:
            "https://m.youtube.com/watch?si=uPcOFQqtFqm1ZQZX&ref=simplebits.com&v=yOzqF7EuXN0&feature=youtu.be",
          title: "#WYYC2026 3A Final 5th Place  - Hajime MIURA - World YoYo Contest 2026",
          description: "YouTube video by International YoYo Federation",
          image_key: "thoughts/52-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mxyqfetshs2q",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mxyqfetshs2q"
          }
        ]
      },
      %{
        number: 51,
        published_at: ~U[2026-10-13 15:24:21Z],
        body: "Apple and their squircles. 🫠",
        images: [%{key: "thoughts/51-1.webp", alt: "Photo posted to Bluesky"}],
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mxrdoeenj22u",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mxrdoeenj22u"
          }
        ]
      },
      %{
        number: 50,
        published_at: ~U[2026-10-06 01:11:40Z],
        body:
          "What an amazing resource if you are functional-curious or if you use it everyday, quite honestly.\n\nhttps://hemanth.github.io/functional-programming-jargon",
        link_card: %{
          url: "https://hemanth.github.io/functional-programming-jargon",
          title: "FP Jargon — Interactive Functional Programming Knowledge Graph",
          description:
            "Interactive knowledge graph exploring 69 functional programming concepts, category theory morphisms, and algebraic structures with JavaScript ES2015 examples.",
          image_key: "thoughts/50-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mx6ar7qfjs2w",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mx6ar7qfjs2w"
          }
        ]
      },
      %{
        number: 49,
        published_at: ~U[2026-10-06 00:29:45Z],
        body: "This was fascinating.\n\nhttps://www.youtube.com/watch?v=JsBZOcqZerk",
        link_card: %{
          url: "https://www.youtube.com/watch?v=JsBZOcqZerk",
          title: "The Insane Real Engineering of the Nazi Enigma Machine",
          description: "YouTube video by Veritasium",
          image_key: "thoughts/49-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mx66gamcis26",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mx66gamcis26"
          }
        ]
      },
      %{
        number: 48,
        published_at: ~U[2026-10-01 16:01:06Z],
        body:
          "September playlist.\n\nhttps://open.spotify.com/playlist/7CXPYAEfeOWCW0ZwxAgG4I?si=a9621678da3e404a",
        link_card: %{
          url: "https://open.spotify.com/playlist/7CXPYAEfeOWCW0ZwxAgG4I",
          title: "September 2026 Steered from jwright",
          description: "Mixtape: September 2026",
          image_key: "thoughts/48-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mwta52gd2w2z",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mwta52gd2w2z"
          }
        ]
      },
      %{
        number: 47,
        published_at: ~U[2026-09-17 02:53:53Z],
        body:
          "Even their guides are beautiful and well-thought-out.\n\nhttps://teenage.engineering/guides/ep-2350",
        link_card: %{
          url: "https://teenage.engineering/guides/ep-2350",
          title: "EP–2350 fx mic",
          description: "EP–2350 guide",
          image_key: "thoughts/47-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mvonmirkl22m",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mvonmirkl22m"
          }
        ]
      },
      %{
        number: 46,
        published_at: ~U[2026-09-16 01:47:02Z],
        body: "This looks insane. Anyone wanna send me an invite?\n\nhttps://typesafe.ai/",
        link_card: %{
          url: "https://typesafe.ai/",
          title: "Home - TypeSafe AI",
          description:
            "TypeSafe AI is an AI lab building machine-native intelligence infrastructure for automation, designed to make decisions within software. Try our first System One Model, Jev, in early access.",
          image_key: "thoughts/46-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mvlzfzikwc2u",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mvlzfzikwc2u"
          }
        ]
      },
      %{
        number: 45,
        published_at: ~U[2026-09-14 13:48:00Z],
        body: "The @cosmdetroit.bsky.social is worth it.",
        video: %{
          key: "thoughts/45.mp4",
          poster_key: "thoughts/45-1.webp",
          alt: "Watching OSU/TX game at Cosm Detroit "
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mviaretl3k2q",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mviaretl3k2q"
          }
        ]
      },
      %{
        number: 44,
        published_at: ~U[2026-09-09 12:47:15Z],
        body: "Big day for  shareholders.\n\nTim Apple is out. John Apple is in.",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mv3l25tazc2a",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mv3l25tazc2a"
          }
        ]
      },
      %{
        number: 43,
        published_at: ~U[2026-09-08 17:50:45Z],
        body:
          "Not a bad spot to watch the big game this weekend. 💸\n\nhttps://www.cosm.com/detroit/events/ncaaf-ohio-state-texas-det-2026-09-12-1930",
        link_card: %{
          url: "https://www.cosm.com/detroit/events/ncaaf-ohio-state-texas-det-2026-09-12-1930",
          title: "NCAAF: #1 Ohio State @ #5 Texas",
          description:
            "Be a part of the action as Ohio State takes on Texas in Shared Reality at Cosm. Experience the game like never before as you're immersed in every tackle, interception, and touchdown. [Time subject to ...",
          image_key: "thoughts/43-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3muzljwjies2o",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3muzljwjies2o"
          }
        ]
      },
      %{
        number: 42,
        published_at: ~U[2026-09-08 16:00:43Z],
        body:
          "Some news I am excited to share. I've been Framed!\n\nhttps://bf.lol/blog/joining-frame",
        link_card: %{
          url: "https://bf.lol/blog/joining-frame",
          title: "Brilliant Fantastic // Joining Frame",
          description: "The 'Available' sign is off. I've been Framed.",
          image_key: "thoughts/42-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3muzff6cd542k",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3muzff6cd542k"
          }
        ]
      },
      %{
        number: 41,
        published_at: ~U[2026-09-08 13:41:07Z],
        body:
          "Wait. That new Elizabeth Holmes movie is a documentary?!? And that was not an actress?!? Holy shit",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3muz5ljyh2c2g",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3muz5ljyh2c2g"
          }
        ]
      },
      %{
        number: 40,
        published_at: ~U[2026-09-05 00:24:20Z],
        body: "So rad.\n\nhttps://www.youtube.com/watch?v=bKmDNBo21Yo",
        link_card: %{
          url: "https://www.youtube.com/watch?v=bKmDNBo21Yo",
          title: "The 18-Year-Old Who DOMINATED Mountain Biking's TOUGHEST Race",
          description: "YouTube video by Red Bull Bike",
          image_key: "thoughts/40-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3muq7nzrsq226",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3muq7nzrsq226"
          }
        ]
      },
      %{
        number: 39,
        published_at: ~U[2026-09-03 15:44:41Z],
        body: "Catch me in Austin in November.\n\nhttps://exmexconf.com/",
        link_card: %{
          url: "https://exmexconf.com/",
          title: "ExMex 2026",
          description:
            "Two days. One track. All Elixir. Join us November 12-13th, 2026 in Austin, TX for an Elixir conference with a little Austin flair.",
          image_key: "thoughts/39-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mums5vvfyk24",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mums5vvfyk24"
          }
        ]
      },
      %{
        number: 38,
        published_at: ~U[2026-09-01 22:52:18Z],
        body:
          "New Tatsu Slack dashboard just dropped! It's niiiioce.\n\nDM me if you want to try it out.\n\nhttps://tatsu.io/changelog/new_dashboard_just_dropped",
        link_card: %{
          url: "https://tatsu.io/changelog/new_dashboard_just_dropped",
          title: "Tatsu :: Kill the meeting",
          description:
            "Another draining meeting? Tatsu in Slack is here to help. It comes with all-new, lightning-fast, meeting-killing upgrades without leaving Slack. Avoid getting caught in another one of those 'could have been an email' meetings, or worse, creating one of those.\n",
          image_key: "thoughts/38-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3muij4pngmr2o",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3muij4pngmr2o"
          }
        ]
      },
      %{
        number: 37,
        published_at: ~U[2026-09-01 22:50:19Z],
        body:
          "August playlist.\n\n>50 tracks in one month!?! https://tape.mx is making this easy work of this.\n\nhttps://open.spotify.com/playlist/4sz9LBMQ8lFj3rR4nQLj3v?si=fa937b858cd74234",
        link_card: %{
          url: "https://open.spotify.com/playlist/4sz9LBMQ8lFj3rR4nQLj3v",
          title: "August 2026 Guileless from jwright",
          description: "Playlist · Jamie · 24 items",
          image_key: "thoughts/37-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3muiiz65qru2r",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3muiiz65qru2r"
          }
        ]
      },
      %{
        number: 36,
        published_at: ~U[2026-09-01 15:56:51Z],
        body: "What a fucking cool app.\n\nhttps://www.playtether.app/",
        link_card: %{
          url: "https://www.playtether.app/",
          title: "Tether: a ball for boring meetings",
          description:
            "Drag it. Throw it. Cut it loose. Keep your hands busy while your ears stay in the room.",
          image_key: "thoughts/36-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3muhrvsva5s2y",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3muhrvsva5s2y"
          }
        ]
      },
      %{
        number: 35,
        published_at: ~U[2026-08-21 17:21:29Z],
        body:
          "Turn your boring analog bike into an e-bike with one bolt 🤣\n\nhttps://www.asus.com/accessories/bike-booster/asus-oxiis/oxiis-intelligent-bike-booster",
        link_card: %{
          url:
            "https://www.asus.com/accessories/bike-booster/asus-oxiis/oxiis-intelligent-bike-booster",
          title: "Oxiis Intelligent Bike Booster｜Bike Booster｜ASUS Global",
          description:
            "ASUS Oxiis E250G1 transforms any bike with 500W peak boost, 50 km eco range, app control, fast USB-C charging, and easy install now for riders",
          image_key: "thoughts/35-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mtmbizwpps2p",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mtmbizwpps2p"
          }
        ]
      },
      %{
        number: 34,
        published_at: ~U[2026-08-21 02:10:43Z],
        body:
          "Trying to launch a Spotify app? In this economy?\n\nhttps://bf.lol/blog/careless-spotify",
        link_card: %{
          url: "https://bf.lol/blog/careless-spotify",
          title: "Brilliant Fantastic // Careless Spotify",
          description: "Trying to launch a Spotify app? In this economy?",
          image_key: "thoughts/34-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mtkomhmdec2f",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mtkomhmdec2f"
          }
        ]
      },
      %{
        number: 33,
        published_at: ~U[2026-08-18 14:42:17Z],
        body:
          "...and the reward for most annoying product backed on @kickstarter.com goes to Keychron. 🏅",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mteh7llm7c2y",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mteh7llm7c2y"
          }
        ]
      },
      %{
        number: 32,
        published_at: ~U[2026-08-11 16:11:24Z],
        body: "A data center wrote this",
        quote: %{
          url: "https://bsky.app/profile/cnn.com/post/3msstbgslgl2o",
          name: "CNN",
          handle: "cnn.com",
          published_at: ~U[2026-08-11 14:30:08Z],
          text:
            "Some data centers have become economic engines for small towns around the country. https://cnn.it/3RN1TEl",
          avatar_key: "thoughts/avatars/cnn.com.webp",
          image_key: "thoughts/32-quote.webp",
          image_alt: "From the post by CNN",
          video: false
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mssywit4tk2u",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mssywit4tk2u"
          }
        ]
      },
      %{
        number: 31,
        published_at: ~U[2026-08-11 16:10:12Z],
        body: "Fat ass couldn’t fit in an F150",
        quote: %{
          url: "https://bsky.app/profile/noahshachtman.bsky.social/post/3msrfltwwec2d",
          name: "Noah Shachtman",
          handle: "noahshachtman.bsky.social",
          published_at: ~U[2026-08-11 00:52:46Z],
          text: "the manliest",
          avatar_key: "thoughts/avatars/noahshachtman.bsky.social.webp",
          image_key: "thoughts/31-quote.webp",
          image_alt: "trump hid in catering cart",
          video: false
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mssyueflfs2u",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mssyueflfs2u"
          }
        ]
      },
      %{
        number: 30,
        published_at: ~U[2026-08-10 22:21:44Z],
        body: "The best of times.",
        images: [
          %{
            key: "thoughts/30-1.webp",
            alt:
              "Screenshot of an email from RetroGit from the Morale repo from 15 years ago, showing IE9 fixes."
          }
        ],
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3msr55s5ny22n",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3msr55s5ny22n"
          }
        ]
      },
      %{
        number: 29,
        published_at: ~U[2026-08-02 12:54:30Z],
        body:
          "July playlist.\n\nhttps://open.spotify.com/playlist/4nPyPo0K5fhm9gXPhiEgRE?si=fc3d72aba7194b27",
        link_card: %{
          url: "https://open.spotify.com/playlist/4nPyPo0K5fhm9gXPhiEgRE?si=fc3d72aba7194b27",
          title: "July 2026 Occupied from jwright",
          description: "Playlist · Jamie · 44 items",
          image_key: "thoughts/29-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3ms3zq4o6rk27",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3ms3zq4o6rk27"
          }
        ]
      },
      %{
        number: 28,
        published_at: ~U[2026-07-30 00:57:11Z],
        body: "Excuse me?",
        images: [%{key: "thoughts/28-1.webp", alt: "A large, very suggestive food. "}],
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mrtaapnpnk26",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mrtaapnpnk26"
          }
        ]
      },
      %{
        number: 27,
        published_at: ~U[2026-07-28 03:59:53Z],
        body:
          "Daughter bought her first car today all by herself. That's pretty dope.\n\nAlso, kinda sad in different ways.\n\nThat's it. That's all I got.",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mrojjkpes22u",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mrojjkpes22u"
          }
        ]
      },
      %{
        number: 26,
        published_at: ~U[2026-07-15 05:03:28Z],
        body:
          "You should watch Murder 101 on Prime. \n\nA story about this absolute legend of what modern education could look like disguised as a true crime documentary.",
        video: %{
          key: "thoughts/26.mp4",
          poster_key: "thoughts/26-1.webp",
          alt: "Video posted to Bluesky"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mqnwzcanac2w",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mqnwzcanac2w"
          }
        ]
      },
      %{
        number: 25,
        published_at: ~U[2026-07-11 22:01:22Z],
        body:
          "What I love most about bro culture is when every dude at the bar is pissed because of some gambling thing.",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mqfnzqmgi22d",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mqfnzqmgi22d"
          }
        ]
      },
      %{
        number: 24,
        published_at: ~U[2026-07-10 01:31:05Z],
        body: "Could spend $1k.\n\nhttps://lostandfoundry.ca/collections/all-products",
        link_card: %{
          url: "https://lostandfoundry.ca/collections/all-products",
          title: "All Products",
          description:
            "Authentic vintage patches featuring categories of automotive, racing, beer, alcohol, tobacco, marlboro, ferrari, farming, agriculture, heritage, cars, trucks",
          image_key: "thoughts/24-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mqaysvv7nk24",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mqaysvv7nk24"
          }
        ]
      },
      %{
        number: 23,
        published_at: ~U[2026-07-08 23:55:25Z],
        body:
          "I wonder if the dude from the Property Brothers did that one twin trick.\n\nhttps://deanblundell.substack.com/p/breaking-peter-thiels-secret-doomsday",
        link_card: %{
          url: "https://deanblundell.substack.com/p/breaking-peter-thiels-secret-doomsday",
          title:
            "BREAKING: Peter Thiel's \"Secret Doomsday Society\" Running Your Government Just Got Hacked, And Holy Shit.",
          description:
            "US Treasury Secretary and Senator, A Saudi Spy Chief, Jared Kushner, Elon Musk, And The Architect Of The Supreme Court. Doomsday Planning, Cult Building, Sex Hookup Workshops. Welcome to \"Dialog.\"",
          image_key: "thoughts/23-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mq6cywtxcs27",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mq6cywtxcs27"
          }
        ]
      },
      %{
        number: 22,
        published_at: ~U[2026-07-05 00:42:52Z],
        body:
          "I am finally off of Heroku for all my apps. The last one being the legacy Tatsu app.\n\nOld Heroku bill was: ~$965\n\nHetzner bill is: $25, Crunchy Bridge: $68, BetterStack for monitoring/error logging: $34, Mailgun: $0\n\nNew hosting bill: $127\n\nHeroku RAM must be gold-plated.",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mpuds3grgs27",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mpuds3grgs27"
          }
        ]
      },
      %{
        number: 21,
        published_at: ~U[2026-07-01 21:38:31Z],
        body:
          "June playlist.\n\nhttps://open.spotify.com/playlist/2E56TO27Jtkrkkh6uzG31d?si=9ec8ff641cf04f45",
        link_card: %{
          url: "https://open.spotify.com/playlist/2E56TO27Jtkrkkh6uzG31d?si=9ec8ff641cf04f45",
          title: "June 2026 Disoriented from jwright",
          description: "Playlist · Jamie · 13 items",
          image_key: "thoughts/21-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mpmi3oji6c2v",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mpmi3oji6c2v"
          }
        ]
      },
      %{
        number: 20,
        published_at: ~U[2026-07-01 15:11:31Z],
        body:
          "Menu design going back almost 100 years.\n\nhttps://pudding.cool/2026/06/menu-collection/",
        link_card: %{
          url: "https://pudding.cool/2026/06/menu-collection/",
          title: "5,000 Restaurant Menus, Years 1880-1920",
          description:
            "Explore the Buttolph Collection from the New York Public Library's archive of historic menus",
          image_key: "thoughts/20-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mplshnwxds24",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mplshnwxds24"
          }
        ]
      },
      %{
        number: 19,
        published_at: ~U[2026-06-29 16:41:17Z],
        body:
          "Happy iPhone release day. 19 years ago today a new brain-melting addiction was released to create a new world-wide zombie-like mutation. Designed in California.\n\nhttps://en.wikipedia.org/wiki/IPhone_(1st_generation)",
        link_card: %{
          url: "https://en.wikipedia.org/wiki/IPhone_(1st_generation)",
          title: "iPhone (1st generation) - Wikipedia",
          description: "",
          image_key: "thoughts/19-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mpgwkdqaj22v",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mpgwkdqaj22v"
          }
        ]
      },
      %{
        number: 18,
        published_at: ~U[2026-06-16 15:50:13Z],
        body:
          "Here, @boniverwi.bsky.social sings about the time he worked as a #Ruby dev but got caught building his #Elixir side project at work.\n\nVery powerful.\n\nhttps://www.dropbox.com/scl/fi/hufq1xg1z07ih8kas910q/I-got-caught-compiling.m4a?rlkey=dlox0txdzhuzuoggrw0lin1rg&dl=0",
        link_card: %{
          url:
            "https://www.dropbox.com/scl/fi/hufq1xg1z07ih8kas910q/I-got-caught-compiling.m4a?rlkey=dlox0txdzhuzuoggrw0lin1rg&dl=0",
          title: "",
          description: ""
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mog5n3ayvk2p",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mog5n3ayvk2p"
          }
        ]
      },
      %{
        number: 17,
        published_at: ~U[2026-06-10 16:31:13Z],
        body:
          "Holes!\n\nWe used to program looking at holes with suites on.\n\nhttps://tangiblemediacollection.com/holes",
        link_card: %{
          url: "https://tangiblemediacollection.com/holes",
          title: "Punched Media | Tangible Media: A Historical Collection",
          description: ""
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mnx54ul7jk25",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mnx54ul7jk25"
          }
        ]
      },
      %{
        number: 16,
        published_at: ~U[2026-06-05 21:34:27Z],
        body:
          "This was fascinating. Hooman intelligence is the best intelligence.\n\nhttps://www.youtube.com/watch?v=E-F2QQuZZGk",
        link_card: %{
          url: "https://www.youtube.com/watch?v=E-F2QQuZZGk",
          title: "The Engineering of Duct Tape",
          description: "YouTube video by engineerguy",
          image_key: "thoughts/16-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mnl3qi2joc2u",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mnl3qi2joc2u"
          }
        ]
      },
      %{
        number: 15,
        published_at: ~U[2026-06-01 18:00:57Z],
        follows: 14,
        body:
          "This was completely supervised by Mixtape. Sign up at https://tape.mx if you want your own. Invites starting to go out.",
        link_card: %{url: "https://tape.mx", title: "Mixtape · Mixtape", description: ""},
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mnanwz5p322s",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mnanwz5p322s"
          }
        ]
      },
      %{
        number: 14,
        published_at: ~U[2026-06-01 18:00:04Z],
        body:
          "May's playlist.\n\nhttps://open.spotify.com/playlist/3mmIhzrhjHA1xdbqqFnidw?si=992be727573a40f3",
        link_card: %{
          url: "https://open.spotify.com/playlist/3mmIhzrhjHA1xdbqqFnidw?si=992be727573a40f3",
          title: "May 2026 Degradation from jwright",
          description: "Playlist · Jamie · 36 items",
          image_key: "thoughts/14-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mnanvhbvnc2s",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mnanvhbvnc2s"
          }
        ]
      },
      %{
        number: 13,
        published_at: ~U[2026-05-25 04:35:17Z],
        body:
          "Highly recommended. Maybe against your garage door tomorrow night. \n\nhttps://open.spotify.com/episode/74p4K97rGvSfBAvp7ARVSc?si=0fsTNeqNRrm5Ahztu39Raw",
        link_card: %{
          url:
            "https://open.spotify.com/episode/74p4K97rGvSfBAvp7ARVSc?si=0fsTNeqNRrm5Ahztu39Raw",
          title: "Lola Young (Radio 1's Big Weekend 2026)",
          description: "Spotify video",
          image_key: "thoughts/13-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mmnnnwveis2k",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mmnnnwveis2k"
          }
        ]
      },
      %{
        number: 12,
        published_at: ~U[2026-05-22 16:00:15Z],
        body:
          "I found this so helpful and hopeful.\n\nRecommended if you are running a #sass & struggling with marketing (that ryhmes).\n\nhttps://www.youtube.com/watch?v=sM_wejWqKz0",
        link_card: %{
          url: "https://www.youtube.com/watch?v=sM_wejWqKz0",
          title: "Why Your SaaS Has a Growth Ceiling (And How to Break It)",
          description: "YouTube video by MicroConf",
          image_key: "thoughts/12-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mmhcjy3gbk2w",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mmhcjy3gbk2w"
          }
        ]
      },
      %{
        number: 11,
        published_at: ~U[2026-05-22 04:17:05Z],
        follows: 10,
        body:
          "To be clear, I am referring to the actual reporting and not the uptime/downtime.\n\nThere is no insight to these little boxes. What am I supposed to do with this information?",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mmg3amsx5c2j",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mmg3amsx5c2j"
          }
        ]
      },
      %{
        number: 10,
        published_at: ~U[2026-05-22 04:15:25Z],
        body:
          "This sort of status reporting does not fit this company and it's products.\n\nIt's honestly, probably a new product. This is poo.",
        images: [
          %{
            key: "thoughts/10-1.webp",
            alt:
              "The Claude Status of various services are just slices of red and green with no intelligence."
          }
        ],
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mmg35n5xxs2j",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mmg35n5xxs2j"
          }
        ]
      },
      %{
        number: 9,
        published_at: ~U[2026-05-18 01:10:19Z],
        body: "ASU had Han Solo. U of A had this douche. Do with that information what you will.",
        quote: %{
          url: "https://bsky.app/profile/404media.co/post/3mm2ivguvq22x",
          name: "404 Media",
          handle: "404media.co",
          published_at: ~U[2026-05-17 13:49:25Z],
          text:
            "Former Google CEO Eric Schmidt was booed throughout this commencement speech at the University of Arizona for his praise of AI. This comes just a week after another commencement speaker who mentioned AI was booed at a school in Florida.\n\nRead more: https://www.404media.co/ucf-ai-commencement-speaker-booed/",
          avatar_key: "thoughts/avatars/404media.co.webp",
          image_key: "thoughts/9-quote.webp",
          image_alt: "From the post by 404 Media",
          video: true
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mm3owygqik2t",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mm3owygqik2t"
          }
        ]
      },
      %{
        number: 8,
        published_at: ~U[2026-05-14 19:42:30Z],
        body:
          "I am sorry, did I drop two dope-ass websites this week? I may have. \n\nCheck out my little passion project Mixtape, at https://tape.mx",
        video: %{
          key: "thoughts/8.mp4",
          poster_key: "thoughts/8-1.webp",
          alt: "Video posted to Bluesky"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mltl7zvsp22g",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mltl7zvsp22g"
          }
        ]
      },
      %{
        number: 7,
        published_at: ~U[2026-05-12 19:54:50Z],
        body: "New website just dropped.\n\nhttps://bf.lol",
        video: %{
          key: "thoughts/7.mp4",
          poster_key: "thoughts/7-1.webp",
          alt: "Video posted to Bluesky"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mlokyawjg22x",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mlokyawjg22x"
          }
        ]
      },
      %{
        number: 6,
        published_at: ~U[2026-05-06 18:02:15Z],
        follows: 5,
        body: "Look at that stitching. AI could never.",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3ml7bvfx2ec2j",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3ml7bvfx2ec2j"
          }
        ]
      },
      %{
        number: 5,
        published_at: ~U[2026-05-06 18:01:44Z],
        body: "I had a peak design era.",
        images: [
          %{
            key: "thoughts/5-1.webp",
            alt: "Screenshot of the Wayback Machine's cached Morale page."
          }
        ],
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3ml7bui2vok2j",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3ml7bui2vok2j"
          }
        ]
      },
      %{
        number: 4,
        published_at: ~U[2026-05-04 21:00:29Z],
        body:
          "This is probably my favorite workflow for coding with agents. Constant great results and so useful.\n\nIf you use Claude or Codex, install it for your next feature.\n\nhttps://github.com/Codename-Inc/spectre",
        link_card: %{
          url: "https://github.com/Codename-Inc/spectre",
          title:
            "GitHub - Codename-Inc/spectre: SPECTRE is an agentic Coding Workflow - /Scope, /Plan, /Execute, /Clean, /Test, /Rebase, /Evaluate - that uses simply step by step product development workflow to genera...",
          description:
            "SPECTRE is an agentic Coding Workflow - /Scope, /Plan, /Execute, /Clean, /Test, /Rebase, /Evaluate - that uses simply step by step product development workflow to generate high quality results from..."
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3ml2kwbeyjk2m",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3ml2kwbeyjk2m"
          }
        ]
      },
      %{
        number: 3,
        published_at: ~U[2026-05-04 16:13:53Z],
        body:
          "My client just let me go due to budgeting issues. \n\nIf you have a need for some help with #elixir or #ruby projects, give me a shout!",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3ml22vs2obk2h",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3ml22vs2obk2h"
          }
        ]
      },
      %{
        number: 2,
        published_at: ~U[2026-05-01 14:24:47Z],
        body: "Outdoor fucking starts today. 🐝💐",
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mksdfxecgs24",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mksdfxecgs24"
          }
        ]
      },
      %{
        number: 1,
        published_at: ~U[2026-05-01 14:24:09Z],
        body:
          "April playlist.\n\nhttps://open.spotify.com/playlist/6xMaoQMEXPvwtzH3ZV9Fga?si=a1b5ad3913104199",
        link_card: %{
          url: "https://open.spotify.com/playlist/6xMaoQMEXPvwtzH3ZV9Fga?si=a1b5ad3913104199",
          title: "April 2026 Hurtled from jwright",
          description: "",
          image_key: "thoughts/1-card.webp"
        },
        echoes: [
          %{
            platform: "Bluesky",
            url: "https://bsky.app/profile/bf.lol/post/3mksdesmekk24",
            platform_id: "at://did:plc:vhjaqiiwhlmort5wbgl2qvcj/app.bsky.feed.post/3mksdesmekk24"
          }
        ]
      }
    ]
  end
end
