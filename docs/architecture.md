# Architecture

An iPhone app in SwiftUI with four tabs and one widget extension. It talks straight to the sources, keeps what it needs on the phone and has no server behind it. There are no third-party packages: everything is Apple's own frameworks and Swift.

```mermaid
flowchart TB
    subgraph web["Sources"]
        inderes["Inderes, GraphQL"]
        official["Central banks and statistics"]
        feeds["Outlets and podcasts"]
    end
    subgraph app["The app"]
        services["Services: ask and decode"]
        stores["Stores: one per subject, on the main actor"]
        universe["Universe: everything as facts"]
        planner["Planner: picks and orders"]
        model["On-device model: shortens texts"]
        views["Views in four tabs"]
    end
    subgraph system["The system"]
        widgets["Widgets"]
        live["Live Activities"]
        notes["Notifications and calendar"]
    end
    inderes --> services
    official --> services
    feeds --> stores
    services --> stores
    stores --> views
    stores --> universe
    universe --> planner
    model --> planner
    planner --> views
    stores --> live
    stores --> notes
    inderes --> widgets
```

With demo data on, the invented samples in `Demo` stand in for the feeds, and everything after them runs the same way. See [demo-data.md](demo-data.md).

## Four ideas

**The phone asks for itself.** Each source is fetched directly, without a key. Nothing about the reader is gathered anywhere, and there is no service to run or to pay for. The price is that the app only knows what it can fetch while it is awake.

**One store per subject.** Prices live in one place, news in another, followed companies in a third. A view reads the store and draws again when it changes. Two screens that show the same share cannot disagree.

**Code decides, the model writes.** What belongs in a briefing, in which order and why a share moves is worked out by ordinary rules that can be tested. The language model on the phone only shortens texts that code has picked, and code checks what it wrote. See [on-device-ai.md](on-device-ai.md).

**A part may fail alone.** Every page is built from several sources. If one does not answer, its last good answer stays, and the rest of the page goes on.

## Folders

| Folder                  | What is in it                                                                                    |
| ----------------------- | ------------------------------------------------------------------------------------------------ |
| `Investor news/App`       | The start, the four tabs, settings, the welcome pages, reminders and the calendar                |
| `Investor news/News`      | Feeds, stories, the filter, the reading list                                                     |
| `Investor news/HCA`       | Presentations, research, the player, transcripts, sign-up and event statistics                   |
| `Investor news/Markets`   | The market page and its tools, Live finance and podcasts                                         |
| `Investor news/Radar`     | Facts, briefings, periods, the inbox, alerts and everything that calls the language model        |
| `Investor news/Companies` | The company page, statements, valuation, estimates, holdings and charts                          |
| `Investor news/Services`  | The requests to Inderes, the official sources and Videosync                                      |
| `Investor news/Shared`    | Cards, lists, chart tools and search that more than one tab uses                                 |
| `Investor news/Demo`      | The invented outlets, companies, people and channels                                             |
| `Investor news widgets`   | The widget extension                                                                             |
| `Tests`                   | Logic tests that run on a Mac without a simulator                                                |
| `Tours`                   | UI tests that walk through the app and take the pictures                                         |
| `scripts`                 | Running the tests and making the pictures                                                        |

The folders follow the tabs, not the kind of file. What a screen shows, the rules behind it and the store it reads from lie next to each other. Something moves to `Shared` when a second tab needs it.

## How the app starts

1. [MyApp](../Investor%20news/App/MyApp.swift) turns demo data on if no choice has been made, and hands the chosen colours and language to every view.
2. [ContentView](../Investor%20news/App/ContentView.swift) builds the four tabs under a [curtain](../Investor%20news/App/LaunchCurtain.swift) with the app's mark, so that the first picture is not an empty list.
3. On the very first start the [welcome pages](features/settings-and-first-run.md) come up.
4. The open tab asks its stores to load. The other tabs wait until they are opened.
5. When the app comes to the front again, stores with old answers fetch new ones, and Radar looks for something worth an alert.

Taps on widgets and Live Activities arrive as links of the app's own kind, `hca://content/` with a number. Taps on notifications go through [ReminderRouter](../Investor%20news/App/Reminders.swift). Both end in the same place in `ContentView`.

## State

A store is an `@Observable` class with one shared instance. These are the ones most screens lean on:

| Store                                                                  | What it holds                                                            |
| ---------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| [MarketDesk](../Investor%20news/Markets/MarketDesk.swift)              | Indexes, shares, announcements, short positions, currencies and the calendar |
| [NewsStore](../Investor%20news/News/NewsStore.swift)                   | Headlines and the stories made of them                                   |
| [Watchlist](../Investor%20news/Radar/Watchlist.swift)                  | The companies you follow                                                 |
| [Holdings](../Investor%20news/Companies/Holdings.swift)                | Number of shares and buying price                                        |
| [Universe](../Investor%20news/Radar/Universe.swift)                    | Everything above as one list of facts                                    |
| [RadarInbox](../Investor%20news/Radar/RadarInbox.swift)                | What is new since last time, and what has been read                      |
| [PeriodStore](../Investor%20news/Radar/PeriodRadar.swift)              | The history behind the week, the month and the year                      |

There is no database. Settings and short lists lie in the phone's preferences, larger things as one JSON file per company or country. The table of what is kept, and for how long, is in [security-and-privacy.md](security-and-privacy.md).

Long lists share one type, [Feed](../Investor%20news/Shared/Feed.swift). It fetches a page at a time, remembers where it got to, skips pages that turn out empty after filtering, and does not call it an error when you leave the screen halfway.

## From a source to a briefing

Radar is where everything meets. Each source has its own shape, so [UniverseBuilder](../Investor%20news/Radar/UniverseBuilder.swift) turns it all into one: a `Fact`. A fact has a kind, a title, a source, a time, the companies it is about and a weight. It also knows its ring: your own companies, HC Andersen Capital's clients, or the market as a whole.

```mermaid
sequenceDiagram
    participant V as View
    participant S as Stores
    participant U as Universe
    participant P as Planner
    participant M as On-device model
    participant C as Number check
    V->>S: load if the answers are old
    S-->>V: prices and headlines, drawn at once
    V->>U: give me the facts
    U->>S: read what is there
    U-->>P: facts with weights
    P->>P: pick, order, merge
    P-->>V: a briefing without the model's texts
    P->>M: shorten these source texts
    M-->>C: a few short points each
    C-->>V: only the ones that hold
```

The briefing is on the screen before the model has written a word. Its sentences are filled in as they are ready. On a phone without Apple Intelligence the last three steps drop out, and the rest is the same. [Radar](features/radar.md) goes through the rules.

## Concurrency

The app is in Swift 5 language mode with the main actor as the default. Everything a view can see is therefore on the main actor, and the exceptions are marked in the code.

- **Work that takes time leaves the main actor.** Feeds are downloaded, read and grouped into stories in `@concurrent` functions, side by side in a task group. One slow outlet has ten seconds, then the others go on without it.
- **Loads run next to each other.** `MarketDesk` starts its ten requests with `async let`. A part that failed is remembered and asked for again at the next refresh, without fetching the rest again.
- **Two askers, one request.** If a second screen asks for something that is on its way, it waits for the same task.
- **Only values cross over.** What goes to the background and back is `Sendable`. The little that is shared, such as the cache of feeds already read, sits behind a `Mutex`.
- **Few at a time where it matters.** The history for the month and the year is fetched for at most four companies at once.

A page that is open refreshes itself: the market every minute, news every two. A page that is closed fetches nothing. How old each kind of answer may get is in [data.md](data.md#how-often).

## In the background

iOS gives the app a short moment now and then, and decides itself when. Three tasks are registered, one per purpose:

| Task                | Earliest                                      | What it does                                                                |
| ------------------- | --------------------------------------------- | --------------------------------------------------------------------------- |
| Radar alerts        | 20 minutes after the last                     | Looks for something new about your companies                                |
| The briefing        | 7:00 and 17:30 on trading days                | Builds a briefing from the facts, without the model, and posts it           |
| Live Activities     | 40 minutes after a presentation began         | Updates or ends the ones that are over                                      |

A briefing that iOS lets through too late is not posted. Morning is until 9:00 and evening until 20:00.

## Widgets and Live Activities

They need three different ways to get their data, because iOS treats them differently.

- **The two widgets fetch for themselves.** A widget runs in a process of its own and cannot see the app's memory. [Next presentation and Latest from HCA](../Investor%20news%20widgets/WidgetData.swift) ask Inderes directly and keep their last answer. They work before the app has been opened. All the app does is to say that it is time to look again when something new has come.
- **Live Activities share a type.** [LiveEventAttributes](../Investor%20news%20widgets/LiveEventAttributes.swift) belongs to both targets. The app fills it in and starts the activity, iOS hands it to the extension, and the extension draws it.
- **The Radar widget shares a file, and is switched off.** Only the app can build a briefing, so [RadarShare](../Investor%20news/Radar/RadarShare.swift) writes the finished one to a container that both can read, and [RadarWidget](../Investor%20news%20widgets/RadarWidget.swift) draws it. A shared container is an app group, which needs a signing team. This project has none, so the widget is in the code but not in the [bundle](../Investor%20news%20widgets/HCAWidgets.swift).

To switch the Radar widget on, choose a team, set the two entitlements files in the root as the targets' code signing entitlements with an app group of your own, and add `RadarWidget()` to the bundle. [Widgets and Live Activities](features/widgets-and-live-activities.md) shows what the other ones do.

## Rules apart from screens

The rules that are easiest to get wrong lie in files without a view: how headlines become [stories](../Investor%20news/News/Stories.swift), how a company is [spotted](../Investor%20news/News/StockNews.swift) in a headline, [why a share moves](../Investor%20news/Radar/MoveExplanation.swift), what counts as a [trading day](../Investor%20news/Markets/TradingDay.swift), the [valuation](../Investor%20news/Companies/Valuation.swift) and the [number check](../Investor%20news/Radar/BriefingVerifier.swift). A Swift package at the root compiles those files where they lie, so the tests try the app's own code and need no simulator. [testing.md](testing.md) has the rest.

## Where to read on

- What each part does: [features](features/README.md)
- How it looks and why: [design.md](design.md)
- What a word means: [glossary.md](glossary.md)
