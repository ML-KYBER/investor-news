# How the pictures and films are made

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
| `SystemTour` | the widgets, the Dynamic Island and the Lock Screen, in Danish because the simulator is. It runs last and with the real clock, since a fixed one also sends the Lock Screen to 1 January. It expects a Home Screen with two pages of apps and puts the widgets on a new, empty page |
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

Three screens are left out on purpose. The team page and the page with a manager's own share trade are not shown, because they are about named people. The staff overview of HCA's clients is not shown, because it is a working page for staff.

## Films and loops

The films in `docs/films` are screen recordings of the same simulator. `Tours/FilmTour.swift` moves through the app and `scripts/films.py` records it, so they can be retaken like the pictures. You also need ffmpeg, on your path or named in `FFMPEG`.

```
scripts/films.py
scripts/films.py market valuation
scripts/films.py --encode
```

The first line takes all nine, the second only the ones named, and the third encodes the last recordings again without the simulator. `SIM` and `BUILD_DIR` work as above, and `FILMS_WORK` says where the raw recordings go (default `/tmp/investor-news-films`).

| Film | Shows |
|---|---|
| `first-run` | the welcome pages and the four tabs |
| `radar-briefing` | the morning briefing and what is new since last time |
| `why-a-stock-moves` | a company page and why the stock is moving |
| `market` | the market tab, the board of companies and two stocks compared |
| `live-and-events` | a sample channel, then an event with countdown and sign-up |
| `news-stories` | the news tab and one story from several outlets |
| `valuation` | the valuation of the invented company |
| `recording-and-transcript` | a sample recording and its transcript |
| `settings` | the demo switch, dark mode and Danish |

For each film the script:

1. Lets the tour open a screen and wait for it, then starts `simctl io recordVideo`, so launches and loading stay out of the film.
2. Cuts every stretch where nothing moves down to two seconds, and joins the takes.
3. Writes an H.264 file 590 pixels wide at 30 frames a second, without an audio track, and a poster in WebP beside it.

The four loops in `docs/images/loops` are nine seconds cut from a film, as animated WebP 360 pixels wide at 12 frames a second. Films and loops are listed in `docs/images/index.json` with a `kind` field, and a film also names its `poster`.

Nothing in a film is played with sound: the channel and the recording use the bundled silent clips, and the sign-up answers on the phone and sends nothing. A film shows the prices of the day it was taken. The section on why a stock moves is only there when the share has moved, so check that film after retaking it.

