# Data

Where everything in the app comes from, how often it is fetched, what is kept, and what the source says about using it. The phone asks each source directly. There is no server in between and no key in the code.

With demo data on, which is how the app starts, news and podcasts are samples and the rest of this page is live. See [demo-data.md](demo-data.md).

## The sources

| Source                                                  | What the app takes                                                                                   | How it is read            |
| ------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- | ------------------------- |
| [Inderes](https://www.inderes.dk)                       | Companies, prices, figures, estimates, announcements, calendar, research, presentations, transcripts | GraphQL, no key, no login |
| [HC Andersen Capital](https://hcandersencapital.dk)     | Whether Morgenbørs is on air                                                                         | A small JSON address      |
| Videosync                                               | Slides, chapters and film for a presentation                                                         | The event's public page   |
| [ECB](https://data.ecb.europa.eu)                       | Reference rates for seven currencies, the euro area 10-year rate                                     | The ECB's data API        |
| [Statistics Denmark](https://www.dst.dk/en)             | The Danish deposit rate and DESTR, the calendar of coming statistics                                 | StatBank's API, one page  |
| [US Treasury](https://home.treasury.gov)                | The 2 and 10-year rates                                                                              | A CSV file per year       |
| [FRED](https://fred.stlouisfed.org/series/DCOILBRENTEU) | Brent oil, from the U.S. Energy Information Administration                                           | A CSV file for one series |
| [Coinbase](https://www.coinbase.com)                    | Bitcoin in dollars, now and 24 hours ago                                                             | One public address        |
| 48 outlets                                              | Headlines                                                                                            | Their own feeds           |
| 13 podcasts                                             | Titles, dates and sound                                                                              | Their own feeds           |

Nearly everything about companies comes from Inderes, the research and films from HC Andersen Capital included. Both are used with consent. The code is in [InderesAPI](../Investor%20news/Services/InderesAPI.swift), [MarketDeskAPI](../Investor%20news/Services/MarketDeskAPI.swift), [MarketsAPI](../Investor%20news/Services/MarketsAPI.swift), [OpenMarketData](../Investor%20news/Services/OpenMarketData.swift) and [Videosync](../Investor%20news/Services/Videosync.swift).

Some figures are worked out in the app and not by the source:

- **Kroner rates.** The ECB quotes against the euro. A dollar in kroner is one of its rates divided by another.
- **Margins, multiples and valuations**, from the figures in the accounts.
- **Period returns and index comparisons**, from the closing prices.
- **Followers over time.** Inderes gives the number today. The app notes it once a day and draws the line from its own notes, so a new install starts with an empty one.

Two lists are kept by hand in the code and go out of date: the members of the C25, with their date shown under the board, and the dates of interest rate decisions in [MacroCalendar](../Investor%20news/Markets/MacroCalendar.swift). ECB dates run to the end of 2028. For the Federal Reserve there is one date, in December 2026.

## How often

| What                                      | When it is fetched                                                        | What is kept                              |
| ----------------------------------------- | ------------------------------------------------------------------------- | ----------------------------------------- |
| Indexes, Danish shares, new announcements | Every minute while Market or Radar is open                                | Memory                                    |
| Currencies, interest rates, oil, bitcoin  | Once when Market is loaded, again when you pull to refresh                | Memory                                    |
| The facts behind Radar                    | When they are more than 5 minutes old                                     | Memory                                    |
| News                                      | Every 2 minutes while News is open                                        | 7 days in the cache, one file per country |
| Podcasts                                  | When the list is more than 2 hours old                                    | Memory                                    |
| The calendar, 45 days ahead               | 10 minutes                                                                | Memory                                    |
| Episodes of Morgenbørs                    | 30 minutes                                                                | Memory                                    |
| Is Morgenbørs on air?                     | At most every 45 seconds, on weekdays from 8 to 12 in Copenhagen          | Memory                                    |
| Price history for a portfolio             | 1 hour                                                                    | Memory                                    |
| Results read for the earnings page        | 3 hours                                                                   | Cache                                     |
| The share after earlier reports           | 6 hours                                                                   | Memory                                    |
| Transcripts                               | Once each                                                                 | Cache                                     |
| The widgets                               | Asked for every 15 minutes. The Radar widget is written but not switched on; it would ask hourly outside trading hours | The last answer and its pictures          |
| Alerts in the background                  | Asked for every 20 minutes. iOS decides                                   | What was already told, for 8 days         |

A page that is not open fetches nothing, apart from the background checks you have turned on. If a source does not answer, the last good answer stays and the rest of the page goes on. What failed is asked for again on the next refresh, without fetching the rest again.

## News

For every item the app takes the headline, the link, the time, the address of the picture, the section and whether the article is behind a paywall. It does not take the article. A tap opens it at the outlet, with the outlet's own page, advertising and paywall.

[MarketNews](../Investor%20news/News/MarketNews.swift) reads the feeds side by side and gives each 10 seconds. One that is slow or down does not hold the others up. If a feed is the same as last time, it is recognised by its fingerprint and not read again. Danish outlets are the default. Another country's are fetched only when you choose it.

Two outlets, Euroinvestor and ProInvestor, are read from their news sitemap, a file they publish for search engines.

The headlines are then grouped into stories and matched to company names. That happens on the phone, by comparing words, and the result is for the reader who holds it. No headline is passed on, sent to a server or used to train anything.

## The outlets

Before this was published, on 29 December 2026, the terms of the outlets in the original app were checked. For the 25 largest they were read closely. For the smaller ones the pages with terms were searched for what they say about feeds, private use, automated reading and data mining. The outlets whose terms do not clearly leave room for a feed reader were left out, and so were those whose terms could not be read. These 48 are left.

- **A reader's own use** means that the terms allow personal, non-commercial use. For most it is said about the feeds, for some about the site as a whole, as at Le Figaro, ANSA and The Local. It is not a licence to run a news service.
- **Nothing said about feeds** means that the outlet publishes a feed and that no rule for it was found in its terms. That is not a yes.
- **Reserves data mining** means that the publisher keeps the right to text and data mining for itself. Read that part before you do more with the headlines than show them.

| Outlet              | Country        | Access      | What the terms allow                                                                           | Reserves data mining | Top story feed |
| ------------------- | -------------- | ----------- | ---------------------------------------------------------------------------------------------- | -------------------- | -------------- |
| Børsen              | Denmark        | Paid        | [A reader's own use](https://borsen.dk/service/rss)                                            | Yes                  | Yes            |
| Finans              | Denmark        | Partly paid | [A reader's own use](https://finans.dk/rss/)                                                   |                      | Yes            |
| DR Penge            | Denmark        | Free        | [A reader's own use](https://www.dr.dk/om-dr/vilkaar-paa-drdk)                                 | Yes                  |                |
| DR Nyheder          | Denmark        | Free        | [A reader's own use](https://www.dr.dk/om-dr/vilkaar-paa-drdk)                                 | Yes                  |                |
| Euroinvestor        | Denmark        | Partly paid | [A reader's own use](https://www.berlingskemedia.dk/ophavsret-og-vilkaar)                      | Yes                  |                |
| Berlingske          | Denmark        | Paid        | [A reader's own use](https://www.berlingskemedia.dk/ophavsret-og-vilkaar)                      | Yes                  |                |
| BT                  | Denmark        | Free        | [A reader's own use](https://www.berlingskemedia.dk/ophavsret-og-vilkaar)                      | Yes                  |                |
| Jyllands-Posten     | Denmark        | Partly paid | [A reader's own use](https://jyllands-posten.dk/rss/)                                          |                      | Yes            |
| Ekstra Bladet       | Denmark        | Partly paid | [A reader's own use](https://ekstrabladet.dk/services/ophavsret-paa-ekstrabladet.dk/4822606)   |                      |                |
| Information         | Denmark        | Paid        | [A reader's own use](https://www.information.dk/ophavsret)                                     | Yes                  |                |
| Politiken           | Denmark        | Paid        | [Nothing said about feeds](https://politiken.dk/rss/)                                          | Yes                  |                |
| TV 2                | Denmark        | Free        | [Nothing said about feeds](https://tv2danmark.dk/)                                             | Yes                  |                |
| ProInvestor         | Denmark        | Free        | [Nothing said about feeds](https://proinvestor.com/handelsbetingelser)                         |                      |                |
| NPinvestor          | Denmark        | Free        | [Nothing said about feeds](https://npinvestor.dk/handelsbetingelser/)                          |                      |                |
| Økonomisk Ugebrev   | Denmark        | Partly paid | [Nothing said about feeds](https://ugebrev.dk/abonnements-og-handelsbetingelser)               |                      |                |
| The Copenhagen Post | Denmark        | Partly paid | [Nothing said about feeds](https://cphpost.dk/terms-and-conditions/)                           |                      |                |
| The Local Denmark   | Denmark        | Paid        | [A reader's own use](https://www.thelocal.dk/terms-of-use)                                     |                      |                |
| ShippingWatch       | Denmark, trade | Paid        | [A reader's own use](https://shippingwatch.dk/service/rss)                                     | Yes                  |                |
| FinansWatch         | Denmark, trade | Paid        | [A reader's own use](https://finanswatch.dk/service/rss)                                       | Yes                  |                |
| EnergiWatch         | Denmark, trade | Paid        | [A reader's own use](https://energiwatch.dk/service/rss)                                       | Yes                  |                |
| MedWatch            | Denmark, trade | Paid        | [A reader's own use](https://medwatch.dk/service/rss)                                          | Yes                  |                |
| EjendomsWatch       | Denmark, trade | Paid        | [A reader's own use](https://ejendomswatch.dk/service/rss)                                     | Yes                  |                |
| ITWatch             | Denmark, trade | Paid        | [A reader's own use](https://itwatch.dk/service/rss)                                           | Yes                  |                |
| AMWatch             | Denmark, trade | Paid        | [A reader's own use](https://amwatch.dk/service/rss)                                           | Yes                  |                |
| KapitalWatch        | Denmark, trade | Paid        | [A reader's own use](https://kapwatch.dk/service/rss)                                          | Yes                  |                |
| DetailWatch         | Denmark, trade | Paid        | [A reader's own use](https://detailwatch.dk/service/rss)                                       | Yes                  |                |
| FødevareWatch       | Denmark, trade | Paid        | [A reader's own use](https://fodevarewatch.dk/service/rss)                                     | Yes                  |                |
| AgriWatch           | Denmark, trade | Paid        | [A reader's own use](https://agriwatch.dk/service/rss)                                         | Yes                  |                |
| MobilityWatch       | Denmark, trade | Paid        | [A reader's own use](https://mobilitywatch.dk/service/rss)                                     | Yes                  |                |
| MediaWatch          | Denmark, trade | Paid        | [A reader's own use](https://mediawatch.dk/service/rss)                                        | Yes                  |                |
| AdvokatWatch        | Denmark, trade | Paid        | [A reader's own use](https://advokatwatch.dk/service/rss)                                      | Yes                  |                |
| PolicyWatch         | Denmark, trade | Paid        | [A reader's own use](https://policywatch.dk/service/rss)                                       | Yes                  |                |
| Kforum              | Denmark, trade | Paid        | [A reader's own use](https://kforum.dk/service/rss)                                            |                      |                |
| Altinget            | Denmark, trade | Paid        | [Nothing said about feeds](https://www.altinget.dk/copyright)                                  | Yes                  |                |
| Computerworld       | Denmark, trade | Free        | [Nothing said about feeds](https://www.computerworld.dk/handelsbetingelser-samarbejdspartnere) |                      |                |
| Maritime Danmark    | Denmark, trade | Free        | [Nothing said about feeds](https://marketing.maritimedanmark.dk/da/ophavsret)                  |                      |                |
| Landbrugsavisen     | Denmark, trade | Paid        | [Nothing said about feeds](https://landbrugsavisen.dk/ophavsret)                               | Yes                  |                |
| BBC                 | Britain        | Free        | [A reader's own use](https://www.bbc.co.uk/usingthebbc/terms-of-use/)                          |                      | Yes            |
| Sky News            | Britain        | Free        | [Nothing said about feeds](https://news.sky.com/info/rss)                                      |                      |                |
| CNBC                | United States  | Partly paid | [Nothing said about feeds](https://www.cnbc.com/terms/)                                        |                      |                |
| Tagesschau          | Germany        | Free        | [A reader's own use](https://www.tagesschau.de/infoservices/rssfeeds)                          |                      | Yes            |
| DW                  | Germany        | Free        | [Nothing said about feeds](https://www.dw.com/en/legal-notice/a-63500643)                      |                      |                |
| Le Monde            | France         | Paid        | [A reader's own use](https://www.lemonde.fr/economie/rss_full.xml)                             |                      |                |
| Le Figaro           | France         | Paid        | [A reader's own use](https://mentions-legales.lefigaro.fr/le-figaro/cgu-figaro)                |                      | Yes            |
| ANSA                | Italy          | Free        | [A reader's own use](https://www.ansa.it/sito/static/disclaimer.html)                          |                      |                |
| ANSA English        | Italy          | Free        | [A reader's own use](https://www.ansa.it/sito/static/disclaimer.html)                          |                      |                |
| The Local Sweden    | Sweden         | Paid        | [A reader's own use](https://www.thelocal.se/terms-of-use)                                     |                      |                |
| The Local Norway    | Norway         | Paid        | [A reader's own use](https://www.thelocal.no/terms-of-use)                                     |                      |                |

The links lead to the terms, or to the page about feeds. For Le Monde it is the feed itself, which carries its own line on use, and for TV 2 the front page of the company, where the rights stand at the foot. The Watch titles share one text. It was read in full for ShippingWatch and compared with the others. No outlet here forbids its feed in `robots.txt`.

If you publish an outlet on this list and would rather not be on it, open an issue and it is taken off.

## Podcasts

[LiveShows](../Investor%20news/Markets/LiveShows.swift) has 13 public feeds, from Saxo Bank, Nordnet, Børsen, Finans, Euroinvestor, Ekstra Bladet, Dansk Aktionærforening, Danske Bank, Nordea, Nykredit and Jyske Bank. The app lists up to 60 episodes of each and plays them from the publisher's own address. Nothing is downloaded to keep.

## Terms of the official figures

| Source             | Terms                                                                                                                                                                                |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| ECB                | [Free to reuse](https://www.ecb.europa.eu/stats/ecb_statistics/governance_and_quality_framework/html/usage_policy.en.html) when the source is named and the figures are not changed  |
| Statistics Denmark | [Free to reuse](https://www.dst.dk/en/presse/kildeangivelse), also commercially, when the source is named. Own calculations must be marked as such                                   |
| US Treasury        | [The site's notices](https://home.treasury.gov/subfooter/site-policies-and-notices) have no rule on reuse. Works of the American federal government are in general free of copyright |
| FRED               | [Personal, non-commercial use](https://fred.stlouisfed.org/legal/). See below                                                                                                        |
| Coinbase           | [Terms for market data](https://www.coinbase.com/legal/market_data). See below                                                                                                       |

Source: ECB statistics. Statistics Denmark, table DNRENTD. U.S. Department of the Treasury, daily yield curve. U.S. Energy Information Administration, Crude Oil Prices: Brent, Europe (DCOILBRENTEU), retrieved from FRED, Federal Reserve Bank of St. Louis.

## Open points

Three things are not settled. Look at them before you build on this:

- **FRED** wants apps to use its API with a key, and does not want its content stored. The app reads the public file for one series, holds it in memory and has no key. The clean way is a key of your own, or the same series straight from the U.S. Energy Information Administration.
- **Coinbase** did not let its terms be read when they were checked, so whether an app may show this price is unknown. Treat it as not allowed until you have read them.
- **Consent does not travel.** HC Andersen Capital's content and Inderes' data are shown here with their consent. If you make an app of your own from this, ask them yourself.

Prices can be delayed and figures can be wrong. Nothing here is investment advice.
