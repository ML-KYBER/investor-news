# The market

The third tab: the day on the Copenhagen exchange, with Stockholm, Helsinki and Oslo beside it, and a set of tools.

| The day | The board | Movers |
| --- | --- | --- |
| <img src="../images/market/pulse.webp" width="240" alt="The C25 and a few lines about the day"> | <img src="../images/market/board.webp" width="240" alt="Companies today, sized and coloured by their move"> | <img src="../images/market/movers.webp" width="240" alt="Gainers, losers and the most traded"> |

While the tab is open, prices and announcements are fetched every minute.

## The day in a few lines

Under the index are short lines that say what kind of day it is. They are written by code from the prices, with no model involved, and a tap opens the page behind each one.

- **How broad it is.** If 60 % or more of the shares move the same way, the day is a broad one. Otherwise it is mixed.
- **Who weighs most.** Market value times the day's move, among the largest companies.
- **The largest gain and fall**, among shares with at least DKK 1 million traded, and why, if something explains it. The rules for that are under [company pages](company-pages.md#why-is-the-stock-moving).
- **The strongest and weakest sector**, counting only sectors with three shares or more.
- **Before the opening**, who reports today and what has been announced since the last close.

Whether the exchange is open is worked out from its opening hours, a calendar of closing days and how fresh the prices are. The [calendar](../../Investor%20news/Markets/TradingDay.swift) is kept by hand and covers 2026 and 2027.

## Companies today

The board shows a group of companies at a glance: HC Andersen Capital's clients, the C25, your own, the largest in Stockholm or the largest in Helsinki. A company with several share classes is shown once, with the one that trades most.

The members of the C25 are a list in the code with a date on it. It is right on that date and has to be updated by hand.

| All of the C25 | Stockholm | Other indexes |
| --- | --- | --- |
| <img src="../images/market/companies.webp" width="240" alt="All companies in the C25"> | <img src="../images/market/stockholm.webp" width="240" alt="The board for Stockholm"> | <img src="../images/market/indexes.webp" width="240" alt="Indexes in the Nordics"> |

## Announcements

Every company announcement, with what kind it is: results, guidance raised or lowered, buybacks, managers' transactions, major shareholders, general meetings. The exchange's own category decides first, then the words in the title. When a company sends the same announcement in Danish and English, you see the one in the app's language.

The kind also decides how much an announcement counts elsewhere. A raised guidance is worth an alert. The weekly report on a buyback is not.

| Announcements | Results season | Stock calendar |
| --- | --- | --- |
| <img src="../images/market/announcements.webp" width="240" alt="Company announcements with their kind"> | <img src="../images/market/season.webp" width="240" alt="The results season with reactions on the day"> | <img src="../images/market/calendar.webp" width="240" alt="The stock calendar"> |

The results season covers the last six weeks and the next five, and shows how each share moved on its report day.

## The media barometer

| Now | The last week |
| --- | --- |
| <img src="../images/market/barometer.webp" width="240" alt="Coverage per company beside the share price"> | <img src="../images/market/barometer-week.webp" width="240" alt="Coverage over seven days"> |

How much is written about a company in 24 hours, next to how its share moves. It is there to find the two odd cases: a share that moves without news, and news that does not move the share.

Coverage is called unusual when there are at least three articles and at least three times the daily average of the six days before. The average is never set below half an article, so that one single article about a quiet company is not a storm.

In the pictures the articles come from the invented outlets, so the numbers are samples. The prices are real.

## Tools

<img src="../images/market/tools.webp" width="240" align="right" alt="The tools, for analysis and market data">

**Analysis** opens statements, valuation, estimates and transcripts for a company you choose. They are described under [company pages](company-pages.md#tools).

**Market data** gathers the lists: markets, companies, results season, compare, screener, announcements, short positions, the stock calendar, dividends, currencies and rates, the macro calendar, listings and general meetings.

<br clear="all">

| Compare | The same in figures | Screener |
| --- | --- | --- |
| <img src="../images/market/compare.webp" width="240" alt="Several shares in one chart"> | <img src="../images/market/compare-figures.webp" width="240" alt="Key figures side by side"> | <img src="../images/market/screener.webp" width="240" alt="Shares filtered by key figures"> |

- **Compare** puts up to four shares and the C25 in one chart, from one month to five years, with their key figures below.
- **The screener** filters on market value, P/E, P/S, dividend yield, EBIT margin and the return over a day, a month or a year.
- **Short positions** are the ones reported to the Danish FSA, from 0.5 % of a company's shares.

| Currencies and rates | Macro calendar | Sectors |
| --- | --- | --- |
| <img src="../images/market/rates.webp" width="240" alt="Currencies, interest rates, oil and bitcoin"> | <img src="../images/market/macro.webp" width="240" alt="Coming interest rate decisions and statistics"> | <img src="../images/market/sectors.webp" width="240" alt="The sectors today"> |

Currencies and interest rates come from central banks and public offices, and [data.md](../data.md) says which. They are reference rates, set once a day, not live quotes.

## Live finance

| Podcasts | A show | A channel |
| --- | --- | --- |
| <img src="../images/market/podcasts.webp" width="240" alt="Podcasts, marked as demo data"> | <img src="../images/market/show.webp" width="240" alt="The page of a podcast"> | <img src="../images/market/channel.webp" width="240" alt="A sample channel playing"> |

A shelf with the morning show, podcasts and financial channels. One [player](../../Investor%20news/Markets/LiveTV.swift) serves them all, with a small player over the tabs, full screen and AirPlay. The channels are samples with two silent clips. The real ones are not in this version, and [hidden.md](../hidden.md) explains it.

## Where in the code

- [MarketDesk](../../Investor%20news/Markets/MarketDesk.swift): everything the tab shows
- [`Markets`](../../Investor%20news/Markets): the page and the tools
- [MediaBarometer](../../Investor%20news/Radar/MediaBarometer.swift): the counting
