# Design

An investor opens the app with a question: how is the market, how are my shares, why is this one falling. The design tries to answer it before anything else gets a word in. The models are Apple's own apps for weather, stocks and health: one large figure, plain words, and room around both.

<p>
<img src="images/market/pulse.webp" width="250" alt="The market tab: the C25 as one large figure, a chart of the day and five lines that say what happened">
<img src="images/market/pulse-dark.webp" width="250" alt="The same screen in dark mode">
<img src="images/company/returns.webp" width="250" alt="A company page with return tiles tinted by the size of the move, and key figures as tiles">
</p>

## Five habits

- **The figure first.** A page opens with its main number or with what is live now. What explains it comes below, in the order one would ask.
- **Colour has to mean something.** Green and red are up and down. Navy is what can be pressed and what is chosen. Orange asks for a second look. A colour that says nothing is left out.
- **Sentences instead of a wall of numbers.** Under the index the app writes what happened, one fact a line: how many shares rose, which one weighed most, the best and the worst. The names are bold and the figures coloured, and each line opens the page behind it. Code writes the sentences, not a language model.
- **Say what is our own sum.** An average is called an average. The valuation says what it is made of, and that it is "a thinking tool, not a target price".
- **Glass is for controls.** The tab bar, the toolbar and the buttons that float use the glass of iOS 26. What is to be read lies on something solid.

## Colour

| Name        | Used for                                | Light     | Dark      |
| ----------- | --------------------------------------- | --------- | --------- |
| `Canvas`    | The page                                | `#FBF9F7` | `#141312` |
| Card        | Everything that lies on the page        | `#FFFFFF` | `#1C1C1E` |
| Accent      | Links, chosen chips, the briefing card  | `#0E2040` | `#9FB6E3` |
| Green, red  | Up, down                                | Apple's   | Apple's   |
| Text        | Primary, secondary and tertiary         | Apple's   | Apple's   |

The app names two colours of its own, a warm paper and a deep navy, in [Assets](../Investor%20news/Assets.xcassets). The rest are the system's, so they follow dark mode and the reader's contrast setting. The navy is far too dark to be a link on black, so in dark mode it turns into a light blue.

The size of a move is in the tint. A return tile goes from 5 to 25 percent of its colour, so a fall of 60 percent looks heavier than one of 12 before either is read. On the board of companies the same idea carries thirty tiles.

A chart may use more colours when it has to keep lines apart: moving averages, companies in a comparison, kinds of news in Radar.

## Type

San Francisco throughout, in Apple's text styles. No font is bundled.

- The one big figure on a page is 44 points, rounded and bold.
- Figures use digits of equal width, so a price that ticks does not make the line jump. The digits roll when the number changes.
- A tile has three lines: what it is, the figure, one line of detail.
- Headings are in sentence case. Only small tags are in capitals: LIVE, a short date, the name of a research house.

The one serif is in the outlets' tiles. The [logos are not here](hidden.md#outlets-logos-and-pictures), so a tile is drawn in the outlet's colour with its name or initials, and a serif looks more like a masthead.

## Building blocks

A page is put together from few parts, and a new page starts with them.

| Part                              | What it is                                                        | Where                                                                  |
| --------------------------------- | ----------------------------------------------------------------- | ---------------------------------------------------------------------- |
| `card()`, `panel()`               | The surface: corners of 22 or 24 points, 16 points inside a panel | [Cards](../Investor%20news/Shared/Cards.swift)                         |
| `SectionTitle`                    | A heading with "Show all" at the right                            | [CompactRows](../Investor%20news/Shared/CompactRows.swift)             |
| `Shelf`                           | Cards in a row, cut at the edge so one can see there are more     | [CompactRows](../Investor%20news/Shared/CompactRows.swift)             |
| `DividedRows`                     | A list inside a panel                                             | [CompactRows](../Investor%20news/Shared/CompactRows.swift)             |
| `FactTile`                        | Label, figure, detail                                             | [MarketBoards](../Investor%20news/Markets/MarketBoards.swift)          |
| `ReturnTile`, `RangeFigure`       | A return with its tint, a price between low and high              | [CompanyParts](../Investor%20news/Companies/CompanyParts.swift)        |
| `ChangePill`, `PercentChange`     | A move, always with its sign                                      | [CompanyParts](../Investor%20news/Companies/CompanyParts.swift), [MarketsView](../Investor%20news/Markets/MarketsView.swift) |
| `DataBar`                         | A row whose background is the bar                                 | [MarketCharts](../Investor%20news/Markets/MarketCharts.swift)          |
| `Chip`                            | A choice among few                                                | [NewsRows](../Investor%20news/News/NewsRows.swift)                     |
| `FigureTable`                     | Years as columns                                                  | [CompanyNumbers](../Investor%20news/Companies/CompanyNumbers.swift)    |

Tiles stand two and two with 12 points between them. Sections stand 36 points apart. That is a lot on a phone, and it is what makes a long page readable.

Two views of the same page, such as News and Stocks, are switched by two large titles beside each other, the chosen one dark. There is no underline and no control around them: the title is the switch.

## Charts

<p>
<img src="images/company/chart-tools.webp" width="250" alt="A company's chart with the tools open: chips for averages, high and low marked, return and volatility below">
<img src="images/company/valuation-sensitivity.webp" width="250" alt="A grid of values per share, green above today's price and red below">
<img src="images/market/movers.webp" width="250" alt="The day's movers as rows with a bar behind each">
</p>

- A line is green or red after the period one is looking at, not after today. The dashed line is where the period began, and on a chart of the day it is yesterday's close.
- The first look has few axis labels and no legend. Whoever wants more taps the ruler: moving averages, high and low, a logarithmic scale, relative strength, momentum, and a finger that measures the change between two days. The choice is remembered.
- The valuation shows a grid of 25 answers beside its one answer. A single value per share looks more certain than it is.

## Motion

- **Two springs do nearly all of it.** `snappy` answers a finger, `smooth` brings in what has been loaded.
- **Actions arrive with the page.** "Sign up" and "Play" used to come in a moment after it, and that looked like a flicker.
- **Waiting says how long.** When the on-device model writes there is a bar and a percentage. The steps are real. Within a step the bar is an estimate, it stops at 95 percent, and after 15 seconds a line says that the work goes on.
- **The app opens once.** On a cold start a frame draws itself and opens onto the news. It waits for the first headlines, but never more than about three seconds.
- **It can be left out.** What happens with less motion asked for is in [accessibility.md](accessibility.md#motion).

## Dark mode

It follows the phone, or a choice in Settings. Cards are lighter than the page, as in iOS itself, so they need no shadow to stand out. Logos keep a white tile, because most of them are drawn for paper. The film player is always dark, and an exported PDF is always light.

## What went out

- **A front page of the day.** The first version opened on "Today", with a bit of everything. When the other tabs had become good, it only repeated them.
- **A welcome tour of thirteen screens.** Now there are two, then the setting up. The rest became tips that appear beside the thing they explain.
- **Lines between unrelated news.** A thread down the side made ten items look like one story.
- **Compact rows with a small picture at the right.** They held more and said less.
- **Six rows of overview in the briefing.** They repeated the headings below them. Each section now has its summary under its own title.

## What is not right yet

- In dark mode the briefing card takes the light blue, and its white text is too faint on it. The figures are in [accessibility.md](accessibility.md#contrast).
- The app is made for the iPhone held upright. On an iPad it runs as an iPhone app.
