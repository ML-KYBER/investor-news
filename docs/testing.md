# Testing

Investor news turns figures, announcements and headlines into short sentences. A wrong one looks just as good as a right one, so the tests go after the rules that decide what a sentence may say. They run on a Mac in seconds, without a simulator, a network connection or the on-device model.

```sh
scripts/test.sh                          # everything
scripts/test.sh --filter StoryTests      # one suite
```

The package asks for Swift 6.2 and macOS 26; it was written with Xcode 27. The first run builds for about half a minute; after that the tests themselves take less than a second. Build files go to the temporary folder, not into the repository.

## What is tested

| Suite | The rule it holds on to |
| --- | --- |
| `NumberCheckTests` | A number in a written sentence has to be a whole number from the source. "5 %" does not pass because the source says "15 %" |
| `StoryTests` | Two outlets on the same news become one story. Two stories on the same company do not, and neither do two headlines that only share everyday words |
| `CompanySpottingTests` | Companies in headlines, with genitives, short names and signs, and the words that only look like a company |
| `AnnouncementTests` | What kind of announcement it is, from the exchange's category first and the title second |
| `MoveExplanationTests` | Why a share moves: which reason wins, when news belongs to today, and when the app says that it found nothing |
| `ResultsTextTests` | Outlook and key figures from a report: a figure has to be in the text, and an expectation has to stand in a sentence about the future |
| `SummaryTests` | Points with invented numbers are dropped, Danish number writing, long texts cut between paragraphs |
| `TranscriptTests` | Questions tied to the right answer, quotes word for word |
| `TradingDayTests` | Closing days, the last session, the last close, and what "since yesterday" means on a Monday or after Easter |
| `CalendarTests` | The app takes no calendar for its name alone, and removes only its own dates: a personal event survives, also in the calendar the app made |
| `MacroCalendarTests` | Central bank decisions in the bank's own time zone, the table of statistics releases |
| `MediaBarometerTests` | When coverage is unusual, which share class stands for a company |
| `ThemeTests` | Themes in the headlines, with each story counted once |
| `FeedTests` | Feeds and news sitemaps, five ways to write a date, broken feeds, pictures, paywall marks, sections |
| `NewsListTests` | Hidden outlets, the filter for free articles, the order of the top stories |
| `ChartTests` | Moving averages, relative strength, momentum, drawdown, volatility, the market map |
| `PortfolioTests` | Beta, correlation, concentration, holdings with too short a history |
| `ValuationTests` | The cash flow model against cases that can be worked out by hand, the growth a price implies, peers |
| `StatementTests` | Growth from quarter to quarter and year to year, the last twelve months, own estimates against results |
| `FormatTests` | Numbers, prices and dates in Danish and English |
| `StringCatalogTests` | Every text has a Danish version with the same placeholders |
| `DemoNewsTests`, `DemoDataTests` | Sample headlines about real companies hold only fetched facts, invented news never points at a listed company, every address is at `example.com`, the sample company's figures add up |

## How it is built

The app is an Xcode project. Next to it lies a `Package.swift` that compiles some of the same source files, in place, as a library for the Mac. There is no copy: a test reads the file the app ships. The package has the app's settings, so code runs on the main actor unless it says otherwise.

This only works for files without iPhone screens in them. Rules that used to sit in the middle of a view have moved to a file of their own in the same folder, such as `Radar/BriefingVerifier.swift`, `Markets/TradingDay.swift` and `Shared/ChartSeries.swift`. A new rule gets tested the same way: put it in a file without views, add the file to the list in `Package.swift`, write the test in `Tests/`.

The build warns about files it does not know. Those are the app's screens and pictures, which the package leaves out on purpose.

## Choices behind it

- **Expected values come from elsewhere.** The closing days are worked out from the date of Easter. The strength index is held against a published example. A company with steady cash is worth that cash divided by the rate, whatever the model does on the way.
- **The model's answer is written by hand.** The checks behind the on-device model take its answer as plain text. A test can hand them the mistakes a model makes: a rounded figure, last quarter's revenue as an expectation, a quote that is nearly right.
- **Each test can fail.** While writing them we broke the rules on purpose in 29 places, one at a time. Every break was caught.
- **Known limits are written down.** Four headlines get the wrong answer today and are marked as known issues: "Pandoras æske", "Tryg trafik" and the space station ISS are taken for companies, and "Fed stemning" for the American central bank. The run lists them and still passes. If one is ever solved, the test says so.
- **Invented names.** The tests use the sample company and sample outlets. Real companies appear where their name is what is being tested. The test of the demo headlines gives a few of them a made-up price move, because the company spotting only knows real names.

## What the tests found

- Volatility in the chart tools counted trading days as if a year had 365 of them, which made it about a fifth too high. It now counts the days that are in the series.
- A share that had not moved for weeks showed a relative strength of 100, as if it had only risen. It now shows 50.
- An own estimate below zero gave the wrong surprise. A loss of 40 against an expected loss of 50 is 20 % better, not 180 %.
- Eight texts had no Danish version.

## What is not tested here

- **Screens.** Layout, colours, gestures and motion need a phone or a simulator, and a pair of eyes.
- **The network.** The tests never call a server. If a source changes its answers, the app notices and the tests do not. Only the reading of what comes back is covered.
- **The on-device model.** Its words differ from run to run and it is not on every machine. The checks around it are tested, the writing is not.
- **What the number check cannot see.** It compares numbers, not what they stand for. "5 million" passes when the source says "5 billion", and so does a rise written as a fall. That is why code decides the facts and the direction, and the model only gets to phrase them.
- **Closing days after 2027.** The list in `TradingDay` ends there and has to be extended by hand.
