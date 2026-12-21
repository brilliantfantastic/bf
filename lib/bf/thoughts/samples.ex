defmodule BrilliantFantastic.Thoughts.Samples do
  @moduledoc """
  Jamie's Bluesky posts from May to December 2026, standing in for Thoughts
  until they can be stored.

  Generated once from Bluesky's public API for `bf.lol`, keeping Jamie's own
  posts and leaving out reposts and replies to other people. A reply to one
  of Jamie's own posts becomes a follow-up. Shortened links have their full address put
  back, a quote post links to the post it quotes, and a video shows its
  thumbnail. Photos were copied from Bluesky into
  `priv/static/images/thoughts/`. Only routed where `:thoughts_enabled`
  is set, never in production.
  """

  alias BrilliantFantastic.Thoughts.Thought

  @doc "All sample Thoughts, newest first."
  @spec all() :: [Thought.t()]
  def all do
    [
      %Thought{
        number: 67,
        published_at: ~N[2026-12-14 22:09:09],
        body: "Finally built out my `README` on GitHub.\n\nhttps://github.com/jwright",
        echoes: [bluesky("3n4nx7cibhs2y")]
      },
      %Thought{
        number: 66,
        published_at: ~N[2026-12-09 01:05:56],
        body:
          "Looks dope.\n\nThat Robert is not having trouble finding work.\n\nhttps://www.youtube.com/watch?v=XR0zx5NUu-I",
        echoes: [bluesky("3n476bunotc2t")]
      },
      %Thought{
        number: 65,
        published_at: ~N[2026-12-04 07:32:18],
        body:
          "Good thing I never ever use this “DoorDash” thing\n\nhttps://bsky.app/profile/did:plc:dzezcmpb3fhcpns4n4xm4ur5/post/3n3t7qoalag2t",
        echoes: [bluesky("3n3tbk5blgk2c")]
      },
      %Thought{
        number: 64,
        published_at: ~N[2026-12-01 18:30:05],
        body:
          "November playlist\n\nhttps://open.spotify.com/playlist/2BHuHeEqJCYIggahncpfau?si=85d47389224e4e38",
        echoes: [bluesky("3n3muvmikap2g")]
      },
      %Thought{
        number: 63,
        published_at: ~N[2026-11-18 03:14:56],
        body: "Looks dope. I can't wait to try.\n\nhttps://www.youtube.com/watch?v=jEyNOYqQ6Jw",
        echoes: [bluesky("3n2klp7cs222a")]
      },
      %Thought{
        number: 62,
        published_at: ~N[2026-11-11 23:26:55],
        body:
          "This may be my favorite slide deck design I made to date. Coming soon to an @exmexconf.bsky.social near you.",
        images: [
          %{
            src: "/images/thoughts/62-1.webp",
            alt:
              "Screenshot of the initial slide for a new talk I am giving at ExMex. A conference for Elixir enthusiasts.\n\nThis is an image of a common 'computer room' from the 1990s."
          }
        ],
        echoes: [bluesky("3n2345xd6l22n")]
      },
      %Thought{
        number: 61,
        published_at: ~N[2026-11-03 05:00:49],
        body:
          "A little movie trick in #slack with, well, moving pictures over several `views.publish` API calls.",
        images: [
          %{
            src: "/images/thoughts/61-1.webp",
            alt: "An MP4 of the Tatsu App Home empty state which displays a movie effect."
          }
        ],
        echoes: [bluesky("3mzf2mqf4f22k")]
      },
      %Thought{
        number: 60,
        published_at: ~N[2026-11-02 01:38:26],
        body:
          "October playlist.\n\nhttps://open.spotify.com/playlist/2rxb6iIZwliJhP7lFn2eq9?si=3ad02a710d6b47b3",
        echoes: [bluesky("3mzc6twqe3c2a")]
      },
      %Thought{
        number: 59,
        published_at: ~N[2026-10-22 04:19:16],
        body:
          "You should come to ExMex if you are interested in learning from some real hoomuns.\n\nI am speaking right after the keynote from @jeg2.me *gulp*.\n\n💰 Use promo code SmokeSignal for $50 off. 💰\n\nhttps://exmexconf.com/#tickets",
        echoes: [bluesky("3mygspfhvvs2f")]
      },
      %Thought{
        number: 58,
        published_at: ~N[2026-10-19 21:19:27],
        body: "the best deskmat?",
        images: [%{src: "/images/thoughts/58-1.webp", alt: "Photo posted to Bluesky"}],
        echoes: [bluesky("3myb2cukflk23")]
      },
      %Thought{
        number: 57,
        published_at: ~N[2026-10-19 16:51:44],
        body:
          "Japan - \"Handy Game Machine\"\nUSA - \"Compact Video Game System\"\n\nGod - Japan is so much cooler.\n\nSource: https://fontsinuse.com/uses/60930/game-boy-logo-console-and-packaging",
        images: [
          %{
            src: "/images/thoughts/57-1.webp",
            alt:
              "Screenshot from article showing box art for both Japan and USA for Gameboy release."
          }
        ],
        echoes: [bluesky("3myale5a4ac2w")]
      },
      %Thought{
        number: 56,
        published_at: ~N[2026-10-17 04:14:06],
        body:
          "deemed dope.\n\n3.9/5 🇳🇴s\n\nhttps://bsky.app/profile/did:plc:sydgpvanh46u766n536r33oa/post/3mxzdsy5onm2n",
        echoes: [bluesky("3my2a3kwcu223")]
      },
      %Thought{
        number: 55,
        published_at: ~N[2026-10-17 03:53:53],
        body:
          "I feel like most dudes won’t get the point of that movie. 🌹\n\nSo good on so many levels. Don’t look at the length. Go in blind. #somanylevels\n\nHashtag youseeeverything",
        echoes: [bluesky("3my26xfuct223")]
      },
      %Thought{
        number: 54,
        published_at: ~N[2026-10-16 15:12:20],
        body: "Handsome boi got a cut today.",
        images: [
          %{src: "/images/thoughts/54-1.webp", alt: "My dog Chewie looking like a handsome boi"}
        ],
        echoes: [bluesky("3mxyufngvvc2o")]
      },
      %Thought{
        number: 53,
        published_at: ~N[2026-10-16 15:06:47],
        body:
          "I’ve had this same shape phone more or less for 20 years. I’m kinda giddy about this overpriced thing I bought today",
        echoes: [bluesky("3mxyu3pi54k2o")]
      },
      %Thought{
        number: 52,
        published_at: ~N[2026-10-16 14:00:36],
        body:
          "Crazy town.\n\nhttps://m.youtube.com/watch?si=uPcOFQqtFqm1ZQZX&ref=simplebits.com&v=yOzqF7EuXN0&feature=youtu.be",
        echoes: [bluesky("3mxyqfetshs2q")]
      },
      %Thought{
        number: 51,
        published_at: ~N[2026-10-13 15:24:21],
        body: "Apple and their squircles. 🫠",
        images: [%{src: "/images/thoughts/51-1.webp", alt: "Photo posted to Bluesky"}],
        echoes: [bluesky("3mxrdoeenj22u")]
      },
      %Thought{
        number: 50,
        published_at: ~N[2026-10-06 01:11:40],
        body:
          "What an amazing resource if you are functional-curious or if you use it everyday, quite honestly.\n\nhttps://hemanth.github.io/functional-programming-jargon",
        echoes: [bluesky("3mx6ar7qfjs2w")]
      },
      %Thought{
        number: 49,
        published_at: ~N[2026-10-06 00:29:45],
        body: "This was fascinating.\n\nhttps://www.youtube.com/watch?v=JsBZOcqZerk",
        echoes: [bluesky("3mx66gamcis26")]
      },
      %Thought{
        number: 48,
        published_at: ~N[2026-10-01 16:01:06],
        body:
          "September playlist.\n\nhttps://open.spotify.com/playlist/7CXPYAEfeOWCW0ZwxAgG4I?si=a9621678da3e404a",
        echoes: [bluesky("3mwta52gd2w2z")]
      },
      %Thought{
        number: 47,
        published_at: ~N[2026-09-17 02:53:53],
        body:
          "Even their guides are beautiful and well-thought-out.\n\nhttps://teenage.engineering/guides/ep-2350",
        echoes: [bluesky("3mvonmirkl22m")]
      },
      %Thought{
        number: 46,
        published_at: ~N[2026-09-16 01:47:02],
        body: "This looks insane. Anyone wanna send me an invite?\n\nhttps://typesafe.ai/",
        echoes: [bluesky("3mvlzfzikwc2u")]
      },
      %Thought{
        number: 45,
        published_at: ~N[2026-09-14 13:48:00],
        body: "The @cosmdetroit.bsky.social is worth it.",
        images: [
          %{src: "/images/thoughts/45-1.webp", alt: "Watching OSU/TX game at Cosm Detroit "}
        ],
        echoes: [bluesky("3mviaretl3k2q")]
      },
      %Thought{
        number: 44,
        published_at: ~N[2026-09-09 12:47:15],
        body: "Big day for  shareholders.\n\nTim Apple is out. John Apple is in.",
        echoes: [bluesky("3mv3l25tazc2a")]
      },
      %Thought{
        number: 43,
        published_at: ~N[2026-09-08 17:50:45],
        body:
          "Not a bad spot to watch the big game this weekend. 💸\n\nhttps://www.cosm.com/detroit/events/ncaaf-ohio-state-texas-det-2026-09-12-1930",
        echoes: [bluesky("3muzljwjies2o")]
      },
      %Thought{
        number: 42,
        published_at: ~N[2026-09-08 16:00:43],
        body:
          "Some news I am excited to share. I've been Framed!\n\nhttps://bf.lol/blog/joining-frame",
        echoes: [bluesky("3muzff6cd542k")]
      },
      %Thought{
        number: 41,
        published_at: ~N[2026-09-08 13:41:07],
        body:
          "Wait. That new Elizabeth Holmes movie is a documentary?!? And that was not an actress?!? Holy shit",
        echoes: [bluesky("3muz5ljyh2c2g")]
      },
      %Thought{
        number: 40,
        published_at: ~N[2026-09-05 00:24:20],
        body: "So rad.\n\nhttps://www.youtube.com/watch?v=bKmDNBo21Yo",
        echoes: [bluesky("3muq7nzrsq226")]
      },
      %Thought{
        number: 39,
        published_at: ~N[2026-09-03 15:44:41],
        body: "Catch me in Austin in November.\n\nhttps://exmexconf.com/",
        echoes: [bluesky("3mums5vvfyk24")]
      },
      %Thought{
        number: 38,
        published_at: ~N[2026-09-01 22:52:18],
        body:
          "New Tatsu Slack dashboard just dropped! It's niiiioce.\n\nDM me if you want to try it out.\n\nhttps://tatsu.io/changelog/new_dashboard_just_dropped",
        echoes: [bluesky("3muij4pngmr2o")]
      },
      %Thought{
        number: 37,
        published_at: ~N[2026-09-01 22:50:19],
        body:
          "August playlist.\n\n>50 tracks in one month!?! https://tape.mx is making this easy work of this.\n\nhttps://open.spotify.com/playlist/4sz9LBMQ8lFj3rR4nQLj3v?si=fa937b858cd74234",
        echoes: [bluesky("3muiiz65qru2r")]
      },
      %Thought{
        number: 36,
        published_at: ~N[2026-09-01 15:56:51],
        body: "What a fucking cool app.\n\nhttps://www.playtether.app/",
        echoes: [bluesky("3muhrvsva5s2y")]
      },
      %Thought{
        number: 35,
        published_at: ~N[2026-08-21 17:21:29],
        body:
          "Turn your boring analog bike into an e-bike with one bolt 🤣\n\nhttps://www.asus.com/accessories/bike-booster/asus-oxiis/oxiis-intelligent-bike-booster",
        echoes: [bluesky("3mtmbizwpps2p")]
      },
      %Thought{
        number: 34,
        published_at: ~N[2026-08-21 02:10:43],
        body:
          "Trying to launch a Spotify app? In this economy?\n\nhttps://bf.lol/blog/careless-spotify",
        echoes: [bluesky("3mtkomhmdec2f")]
      },
      %Thought{
        number: 33,
        published_at: ~N[2026-08-18 14:42:17],
        body:
          "...and the reward for most annoying product backed on @kickstarter.com goes to Keychron. 🏅",
        echoes: [bluesky("3mteh7llm7c2y")]
      },
      %Thought{
        number: 32,
        published_at: ~N[2026-08-11 16:11:24],
        body:
          "A data center wrote this\n\nhttps://bsky.app/profile/did:plc:dzezcmpb3fhcpns4n4xm4ur5/post/3msstbgslgl2o",
        echoes: [bluesky("3mssywit4tk2u")]
      },
      %Thought{
        number: 31,
        published_at: ~N[2026-08-11 16:10:12],
        body:
          "Fat ass couldn’t fit in an F150\n\nhttps://bsky.app/profile/did:plc:5gdjq6qb6oratqtdfchsqbr4/post/3msrfltwwec2d",
        echoes: [bluesky("3mssyueflfs2u")]
      },
      %Thought{
        number: 30,
        published_at: ~N[2026-08-10 22:21:44],
        body: "The best of times.",
        images: [
          %{
            src: "/images/thoughts/30-1.webp",
            alt:
              "Screenshot of an email from RetroGit from the Morale repo from 15 years ago, showing IE9 fixes."
          }
        ],
        echoes: [bluesky("3msr55s5ny22n")]
      },
      %Thought{
        number: 29,
        published_at: ~N[2026-08-02 12:54:30],
        body:
          "July playlist.\n\nhttps://open.spotify.com/playlist/4nPyPo0K5fhm9gXPhiEgRE?si=fc3d72aba7194b27",
        echoes: [bluesky("3ms3zq4o6rk27")]
      },
      %Thought{
        number: 28,
        published_at: ~N[2026-07-30 00:57:11],
        body: "Excuse me?",
        images: [%{src: "/images/thoughts/28-1.webp", alt: "A large, very suggestive food. "}],
        echoes: [bluesky("3mrtaapnpnk26")]
      },
      %Thought{
        number: 27,
        published_at: ~N[2026-07-28 03:59:53],
        body:
          "Daughter bought her first car today all by herself. That's pretty dope.\n\nAlso, kinda sad in different ways.\n\nThat's it. That's all I got.",
        echoes: [bluesky("3mrojjkpes22u")]
      },
      %Thought{
        number: 26,
        published_at: ~N[2026-07-15 05:03:28],
        body:
          "You should watch Murder 101 on Prime. \n\nA story about this absolute legend of what modern education could look like disguised as a true crime documentary.",
        images: [%{src: "/images/thoughts/26-1.webp", alt: "Photo posted to Bluesky"}],
        echoes: [bluesky("3mqnwzcanac2w")]
      },
      %Thought{
        number: 25,
        published_at: ~N[2026-07-11 22:01:22],
        body:
          "What I love most about bro culture is when every dude at the bar is pissed because of some gambling thing.",
        echoes: [bluesky("3mqfnzqmgi22d")]
      },
      %Thought{
        number: 24,
        published_at: ~N[2026-07-10 01:31:05],
        body: "Could spend $1k.\n\nhttps://lostandfoundry.ca/collections/all-products",
        echoes: [bluesky("3mqaysvv7nk24")]
      },
      %Thought{
        number: 23,
        published_at: ~N[2026-07-08 23:55:25],
        body:
          "I wonder if the dude from the Property Brothers did that one twin trick.\n\nhttps://deanblundell.substack.com/p/breaking-peter-thiels-secret-doomsday",
        echoes: [bluesky("3mq6cywtxcs27")]
      },
      %Thought{
        number: 22,
        published_at: ~N[2026-07-05 00:42:52],
        body:
          "I am finally off of Heroku for all my apps. The last one being the legacy Tatsu app.\n\nOld Heroku bill was: ~$965\n\nHetzner bill is: $25, Crunchy Bridge: $68, BetterStack for monitoring/error logging: $34, Mailgun: $0\n\nNew hosting bill: $127\n\nHeroku RAM must be gold-plated.",
        echoes: [bluesky("3mpuds3grgs27")]
      },
      %Thought{
        number: 21,
        published_at: ~N[2026-07-01 21:38:31],
        body:
          "June playlist.\n\nhttps://open.spotify.com/playlist/2E56TO27Jtkrkkh6uzG31d?si=9ec8ff641cf04f45",
        echoes: [bluesky("3mpmi3oji6c2v")]
      },
      %Thought{
        number: 20,
        published_at: ~N[2026-07-01 15:11:31],
        body:
          "Menu design going back almost 100 years.\n\nhttps://pudding.cool/2026/06/menu-collection/",
        echoes: [bluesky("3mplshnwxds24")]
      },
      %Thought{
        number: 19,
        published_at: ~N[2026-06-29 16:41:17],
        body:
          "Happy iPhone release day. 19 years ago today a new brain-melting addiction was released to create a new world-wide zombie-like mutation. Designed in California.\n\nhttps://en.wikipedia.org/wiki/IPhone_(1st_generation)",
        echoes: [bluesky("3mpgwkdqaj22v")]
      },
      %Thought{
        number: 18,
        published_at: ~N[2026-06-16 15:50:13],
        body:
          "Here, @boniverwi.bsky.social sings about the time he worked as a #Ruby dev but got caught building his #Elixir side project at work.\n\nVery powerful.\n\nhttps://www.dropbox.com/scl/fi/hufq1xg1z07ih8kas910q/I-got-caught-compiling.m4a?rlkey=dlox0txdzhuzuoggrw0lin1rg&dl=0",
        echoes: [bluesky("3mog5n3ayvk2p")]
      },
      %Thought{
        number: 17,
        published_at: ~N[2026-06-10 16:31:13],
        body:
          "Holes!\n\nWe used to program looking at holes with suites on.\n\nhttps://tangiblemediacollection.com/holes",
        echoes: [bluesky("3mnx54ul7jk25")]
      },
      %Thought{
        number: 16,
        published_at: ~N[2026-06-05 21:34:27],
        body:
          "This was fascinating. Hooman intelligence is the best intelligence.\n\nhttps://www.youtube.com/watch?v=E-F2QQuZZGk",
        echoes: [bluesky("3mnl3qi2joc2u")]
      },
      %Thought{
        number: 15,
        published_at: ~N[2026-06-01 18:00:57],
        follows: 14,
        body:
          "This was completely supervised by Mixtape. Sign up at https://tape.mx if you want your own. Invites starting to go out.",
        echoes: [bluesky("3mnanwz5p322s")]
      },
      %Thought{
        number: 14,
        published_at: ~N[2026-06-01 18:00:04],
        body:
          "May's playlist.\n\nhttps://open.spotify.com/playlist/3mmIhzrhjHA1xdbqqFnidw?si=992be727573a40f3",
        echoes: [bluesky("3mnanvhbvnc2s")]
      },
      %Thought{
        number: 13,
        published_at: ~N[2026-05-25 04:35:17],
        body:
          "Highly recommended. Maybe against your garage door tomorrow night. \n\nhttps://open.spotify.com/episode/74p4K97rGvSfBAvp7ARVSc?si=0fsTNeqNRrm5Ahztu39Raw",
        echoes: [bluesky("3mmnnnwveis2k")]
      },
      %Thought{
        number: 12,
        published_at: ~N[2026-05-22 16:00:15],
        body:
          "I found this so helpful and hopeful.\n\nRecommended if you are running a #sass & struggling with marketing (that ryhmes).\n\nhttps://www.youtube.com/watch?v=sM_wejWqKz0",
        echoes: [bluesky("3mmhcjy3gbk2w")]
      },
      %Thought{
        number: 11,
        published_at: ~N[2026-05-22 04:17:05],
        follows: 10,
        body:
          "To be clear, I am referring to the actual reporting and not the uptime/downtime.\n\nThere is no insight to these little boxes. What am I supposed to do with this information?",
        echoes: [bluesky("3mmg3amsx5c2j")]
      },
      %Thought{
        number: 10,
        published_at: ~N[2026-05-22 04:15:25],
        body:
          "This sort of status reporting does not fit this company and it's products.\n\nIt's honestly, probably a new product. This is poo.",
        images: [
          %{
            src: "/images/thoughts/10-1.webp",
            alt:
              "The Claude Status of various services are just slices of red and green with no intelligence."
          }
        ],
        echoes: [bluesky("3mmg35n5xxs2j")]
      },
      %Thought{
        number: 9,
        published_at: ~N[2026-05-18 01:10:19],
        body:
          "ASU had Han Solo. U of A had this douche. Do with that information what you will.\n\nhttps://bsky.app/profile/did:plc:vcepp6trx4vpe5ourxso4tjl/post/3mm2ivguvq22x",
        echoes: [bluesky("3mm3owygqik2t")]
      },
      %Thought{
        number: 8,
        published_at: ~N[2026-05-14 19:42:30],
        body:
          "I am sorry, did I drop two dope-ass websites this week? I may have. \n\nCheck out my little passion project Mixtape, at https://tape.mx",
        images: [%{src: "/images/thoughts/8-1.webp", alt: "Photo posted to Bluesky"}],
        echoes: [bluesky("3mltl7zvsp22g")]
      },
      %Thought{
        number: 7,
        published_at: ~N[2026-05-12 19:54:50],
        body: "New website just dropped.\n\nhttps://bf.lol",
        images: [%{src: "/images/thoughts/7-1.webp", alt: "Photo posted to Bluesky"}],
        echoes: [bluesky("3mlokyawjg22x")]
      },
      %Thought{
        number: 6,
        published_at: ~N[2026-05-06 18:02:15],
        follows: 5,
        body: "Look at that stitching. AI could never.",
        echoes: [bluesky("3ml7bvfx2ec2j")]
      },
      %Thought{
        number: 5,
        published_at: ~N[2026-05-06 18:01:44],
        body: "I had a peak design era.",
        images: [
          %{
            src: "/images/thoughts/5-1.webp",
            alt: "Screenshot of the Wayback Machine's cached Morale page."
          }
        ],
        echoes: [bluesky("3ml7bui2vok2j")]
      },
      %Thought{
        number: 4,
        published_at: ~N[2026-05-04 21:00:29],
        body:
          "This is probably my favorite workflow for coding with agents. Constant great results and so useful.\n\nIf you use Claude or Codex, install it for your next feature.\n\nhttps://github.com/Codename-Inc/spectre",
        echoes: [bluesky("3ml2kwbeyjk2m")]
      },
      %Thought{
        number: 3,
        published_at: ~N[2026-05-04 16:13:53],
        body:
          "My client just let me go due to budgeting issues. \n\nIf you have a need for some help with #elixir or #ruby projects, give me a shout!",
        echoes: [bluesky("3ml22vs2obk2h")]
      },
      %Thought{
        number: 2,
        published_at: ~N[2026-05-01 14:24:47],
        body: "Outdoor fucking starts today. 🐝💐",
        echoes: [bluesky("3mksdfxecgs24")]
      },
      %Thought{
        number: 1,
        published_at: ~N[2026-05-01 14:24:09],
        body:
          "April playlist.\n\nhttps://open.spotify.com/playlist/6xMaoQMEXPvwtzH3ZV9Fga?si=a1b5ad3913104199",
        echoes: [bluesky("3mksdesmekk24")]
      }
    ]
  end

  defp bluesky(rkey),
    do: %{platform: "Bluesky", url: "https://bsky.app/profile/bf.lol/post/" <> rkey}
end
