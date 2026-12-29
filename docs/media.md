# How the pictures are made

Every picture in `docs/images` is a real screen of the app, taken in the iPhone simulator by a script. Nothing is drawn or retouched. If a screen changes, run the script again and the pictures follow.

## Retake them

You need Xcode 27 with an iPhone 18 Pro simulator, and Python 3 with Pillow (`python3 -m pip install pillow`).

```
scripts/screenshots.sh
```

A full round takes about half an hour. To take only some of them, name a tour or a single step:

```
scripts/screenshots.sh NewsTour
scripts/screenshots.sh CompanyTour/testValuation RadarTour/testBriefing
```

| Variable | What it sets | Default |
|---|---|---|
| `SIM` | the simulator's id | the first iPhone 18 Pro |
| `BUILD_DIR` | where the build goes | `/tmp/investor-news-build` |
| `SHOTS_DIR` | where the full-size PNG files go | `/tmp/investor-news-shots` |

If `xcrun` cannot find `simctl`, set `DEVELOPER_DIR` to `/Applications/Xcode.app/Contents/Developer`.

## What the script does

1. Starts the simulator and sets the status bar to 9:41 with full battery and full signal.
2. Builds the app and the `Tours` target, which is a set of UI tests, and installs the app afresh, so every round starts from the same state.
3. Runs `scripts/seed.py`: marks the welcome pages as seen, writes six holdings and signs in with the sample account, so Radar follows six companies.
4. Runs the tours. Each one opens a screen, waits until nothing is loading, scrolls to a heading or taps a button, and saves a picture with a short note beside it.
5. Clears the status bar and runs `scripts/pictures.py`, which makes each picture 603 pixels wide in WebP, quality 82, and updates `docs/images/index.json`.

## The tours

| Tour | Covers |
|---|---|
| `NewsTour` | the news tab, stories, sample articles, filter, reading list, search |
| `HCATour` | presentations, research, events, the player, transcripts, statistics |
| `MarketTour` | the market tab, the tools, sample channels and podcasts |
| `RadarTour` | the briefing, since last time, the periods, Ask Radar |
| `CompanyTour` | a company page, chart tools, statements, valuation, estimates |
| `SettingsTour` | the welcome pages, settings, accounts, the notes for hidden parts |
| `SystemTour` | the widgets, the Dynamic Island and the Lock Screen, in Danish because the simulator is. It expects a Home Screen with two pages of apps and puts the widgets on a new, empty page |
| `DarkTour`, `DanishTour`, `LargeTextTour` | a selection again in dark mode, in Danish and with large text |

The tours use the launch arguments in `App/ContentView.swift`. `-tab radar` opens a tab, `-open company/Novo-Nordisk` opens a screen on its own, and `-language`, `-appearance` and `-demoData` set the look. They work by hand too, with `xcrun simctl launch`.

## The index

`docs/images/index.json` has one entry per picture:

| Field | Meaning |
|---|---|
| `file` | path under `docs/images` |
| `title` | what the picture shows |
| `area` | `news`, `hca`, `market`, `radar`, `company`, `settings` or `system` |
| `language` | `en` or `da` |
| `appearance` | `light` or `dark` |
| `textSize` | `standard` or `large`, the largest size before the accessibility sizes |
| `route` | the launch arguments the tour started from |

Variants end in `-dark`, `-danish` or `-large-text`.

## What is real in them

Prices, announcements, research and events are live, so a new round shows the day it was taken. News, channels, podcasts, sign-ups and the valuation are samples and carry the "Demo data" mark. The rules are in [demo-data.md](demo-data.md).

Three screens are left out on purpose. The team page and the page with a manager's own share trade are not shown, because they are about named people. The staff overview of HCA's clients is not shown, because it ranks real companies by how long it is since HCA last wrote about them.
