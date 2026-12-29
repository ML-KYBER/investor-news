# Investor news

An iPhone app for investors in Danish listed companies. It is built around HC Andersen Capital's research and programmes and Inderes' data, and it gathers the day's news, prices and announcements into one short briefing about the companies you follow.

Everything happens on the phone. There is no server behind it, no account to make, no third-party package, and the language model that shortens the texts is the one built into the iPhone.

<img src="docs/banner.webp" alt="Five screens from the app: the news, a company page, the morning briefing, the market and a transcript">

About 44,000 lines of Swift in SwiftUI, in Danish and English. This is the code of the whole app, apart from [a few parts that could not be published](docs/hidden.md). Those have samples or a note in their place, so the app can be tried from end to end.

## The four tabs

<table>
  <tr>
    <td width="25%">
      <picture>
        <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/news/top-stories.webp">
        <img src="docs/images/loops/news.webp" alt="The news tab, and one story with the headlines of several outlets">
      </picture>
    </td>
    <td width="25%">
      <picture>
        <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/hca/event-recording.webp">
        <img src="docs/images/loops/hca.webp" alt="A recorded presentation, and the call as a transcript">
      </picture>
    </td>
    <td width="25%">
      <picture>
        <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/market/pulse.webp">
        <img src="docs/images/loops/market.webp" alt="The market tab with the index, a board of companies and a comparison">
      </picture>
    </td>
    <td width="25%">
      <picture>
        <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/radar/briefing.webp">
        <img src="docs/images/loops/radar.webp" alt="The morning briefing, and what is new since last time">
      </picture>
    </td>
  </tr>
  <tr>
    <td valign="top"><b><a href="docs/features/news.md">News</a></b>: headlines from many outlets, gathered so that one event is one card and not eight</td>
    <td valign="top"><b><a href="docs/features/hca.md">HCA</a></b>: HC Andersen Capital's presentations, research and morning show, with searchable transcripts</td>
    <td valign="top"><b><a href="docs/features/market.md">The market</a></b>: the day on the exchange in a few lines, and the tools to look closer</td>
    <td valign="top"><b><a href="docs/features/radar.md">Radar</a></b>: a briefing about your companies, and everything that is new since last time</td>
  </tr>
</table>

Behind the tabs:

<table>
  <tr>
    <td width="25%"><img src="docs/images/company/why-it-moves.webp" alt="A card that says why a share moves, with the articles behind it"></td>
    <td width="25%"><img src="docs/images/company/valuation.webp" alt="The valuation of an invented company, with assumptions that can be changed"></td>
    <td width="25%"><img src="docs/images/market/barometer.webp" alt="Companies placed by how much is written about them and how their share moves"></td>
    <td width="25%"><img src="docs/images/system/widgets-danish.webp" alt="Two widgets on a Home Screen, in Danish"></td>
  </tr>
  <tr>
    <td valign="top"><b><a href="docs/features/company-pages.md#why-is-the-stock-moving">Why a stock moves</a></b>: a reason with its source, or "Nothing new found"</td>
    <td valign="top"><b><a href="docs/features/company-pages.md#tools">Valuation</a></b>: a cash flow model with your own assumptions</td>
    <td valign="top"><b><a href="docs/features/market.md#the-media-barometer">The media barometer</a></b>: shares that move without news, and news that moves nothing</td>
    <td valign="top"><b><a href="docs/features/widgets-and-live-activities.md">Widgets and Live Activities</a></b>: the next presentation, also on the Lock Screen</td>
  </tr>
</table>

There is more in [the tour](docs/tour.md): nine short films and the pictures, area by area.

## Real, sample and hidden

- **Real:** the code, and the prices, companies, figures, announcements, research, presentations and official rates. They are fetched live.
- **Sample:** the news, podcasts, TV channels, event sign-ups, one account and one company, Tindvik Energi. They are invented for this repository and carry the mark "Demo data". Nothing is invented about a real company. A switch in Settings turns the samples off, and the app then reads 49 real outlets and 13 podcasts. See [demo data](docs/demo-data.md).
- **Hidden:** two logins, the live TV streams and a few readers of other people's pages. [Hidden parts](docs/hidden.md) says what each one does, how it was made, why it is not here and what stands in.

The event sign-up never sends anything in this version. It answers on the phone.

## Ten minutes

1. Watch [the briefing](docs/films/radar-briefing.mp4) and [why a stock moves](docs/films/why-a-stock-moves.mp4), under half a minute each.
2. Read [what went wrong first](docs/on-device-ai.md#what-went-wrong-first), about a language model that turned an appointment into a departure.
3. Read one decision, [a reason, or nothing found](docs/decisions/a-reason-or-nothing.md).
4. Open [the number check](Investor%20news/Radar/BriefingVerifier.swift). It is sixteen lines, and most of what the model writes has to pass it.
5. Run `scripts/test.sh`.

## Where to start reading

- **A model that is not trusted.** In a briefing, code picks the facts, the order and the numbers. The model on the phone only shortens one text at a time, and a sentence with a number that is not in the source is thrown away. See [how it works](docs/on-device-ai.md) and [the briefing](Investor%20news/Radar/Briefing.swift).
- **Eight headlines, one story.** Word counting in nine languages, with one rule that did most of the work: two headlines must share a name or a number. See [how it works](docs/decisions/one-story-many-outlets.md) and [the grouping](Investor%20news/News/Stories.swift).
- **A reason with evidence.** The possible reasons for a move are tried in a fixed order, and none is an answer too. See [how it works](docs/decisions/a-reason-or-nothing.md) and [the rules](Investor%20news/Radar/MoveExplanation.swift).
- **Live Activities without a server.** The phone plans them days ahead and keeps quiet about what it cannot know. See [how it works](docs/decisions/live-activities-without-push.md) and [the planning](Investor%20news/HCA/LiveActivities.swift).
- **Tests on the app's own files, without a simulator.** A package beside the Xcode project compiles the rules where they lie. See [how it works](docs/testing.md) and [the package](Package.swift).

## Run it

You need a Mac with Xcode 27 and a simulator with iOS 26 or newer. There is nothing to install and no key to get.

1. Clone the repository and open `Investor news.xcodeproj`.
2. Choose the scheme "Investor news" and an iPhone simulator.
3. Press Run. The first build takes a few minutes.

The app starts with demo data on. Prices and announcements are live, so it needs a network connection. For an iPhone of your own, choose your team under Signing & Capabilities for the app and the widgets, and bundle ids of your own.

From the terminal, with a simulator already running:

```sh
xcodebuild -project "Investor news.xcodeproj" -scheme "Investor news" \
  -configuration Debug -destination "generic/platform=iOS Simulator" \
  -derivedDataPath /tmp/investor-news-build -quiet build
xcrun simctl install booted "/tmp/investor-news-build/Build/Products/Debug-iphonesimulator/Investor news.app"
xcrun simctl launch booted io.github.ml-kyber.investornews -language en -tab radar
```

If `xcodebuild` or `simctl` is not found, set `DEVELOPER_DIR` to `/Applications/Xcode.app/Contents/Developer`. Every screen has [an address of its own](docs/demo-data.md#going-straight-to-a-screen) for the last line.

Summaries and Ask Radar need Apple Intelligence. Without it the briefing is still there, put together from the facts.

## The tests

```sh
scripts/test.sh            # 138 tests of the rules, on the Mac, in seconds
scripts/check.sh           # the same, after a check of files, links and pictures
scripts/check.sh --build   # and a build of the app
```

[Testing](docs/testing.md) says what they hold on to, and what is not tested. The pictures and films are taken by [scripts too](docs/media.md).

## Read more

| Document | What is in it |
| --- | --- |
| [The tour](docs/tour.md) | Films and pictures of the whole app |
| [Features](docs/features/README.md) | One page for each part: what it does and the rules behind it |
| [Architecture](docs/architecture.md) | How it hangs together, and where things are |
| [On-device AI](docs/on-device-ai.md) | What the model does, what it may not do and how it is checked |
| [Decisions](docs/decisions/README.md) | Eighteen choices, why they were made and what they cost |
| [Hidden parts](docs/hidden.md) | What is not here, why, and what stands in |
| [Demo data](docs/demo-data.md) | What is a sample, and how the samples are made |
| [Data](docs/data.md) | Every source, how often it is asked and what its terms say |
| [Security and privacy](docs/security-and-privacy.md) | What is stored, what leaves the phone and where it stops |
| [Design](docs/design.md) | Colours, type, cards, charts and motion |
| [Accessibility](docs/accessibility.md), [localisation](docs/localisation.md), [performance](docs/performance.md) | The habits, the measurements and what is missing |
| [Testing](docs/testing.md) | What is tested, what is not, and what the tests found |
| [Pictures and films](docs/media.md) | How they are taken, so that anyone can take them again |
| [Glossary](docs/glossary.md) | The app's own words, and a few from the trade |
| [Changelog](CHANGELOG.md) | What came when |
| [Parts by others](THIRD-PARTY.md) | Data, names, logos and fonts |
| [How to take part](CONTRIBUTING.md) | Reporting a fault, and how the code is written |

## Rights

All rights reserved. You may read this repository, and build and run the app on your own device to evaluate it. You may not copy or reuse the code, the design, the texts, the pictures or the films without written permission. The full text is in [LICENSE](LICENSE).

HC Andersen Capital's content and Inderes' data are shown with their consent. The app is independent work and not a product of either. Names, logos, headlines and figures belong to their owners, and [NOTICE](NOTICE) and [THIRD-PARTY.md](THIRD-PARTY.md) say which. Nothing in the app is investment advice.
