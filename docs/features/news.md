# News

The first tab. Headlines from many outlets, gathered into stories, so that one event is one card and not eight.

| Top stories | Latest | Stocks |
| --- | --- | --- |
| <img src="../images/news/top-stories.webp" width="240" alt="The News tab with one large story and smaller ones below"> | <img src="../images/news/latest.webp" width="240" alt="The latest headlines in the order they came"> | <img src="../images/news/stock-news.webp" width="240" alt="The Stocks side with news about listed companies"> |

## What is on the page

The title is a switch. **News** is everything. **Stocks** is only what concerns listed companies and markets, and there you can also narrow the list to the companies you follow. HC Andersen Capital's own posts are shown under Stocks.

From the top:

1. Filter buttons for categories, sources and dates.
2. Top stories: one large and four small.
3. The latest eight, by time.
4. Up to five themes that are busy right now. A theme needs two fresh stories.
5. The outlets, each with a page of its own.

<img src="../images/news/themes.webp" width="240" alt="Shelves with themes that are busy right now">

While the tab is open, the feeds are read again every two minutes.

## From headlines to stories

Each outlet writes its own headline about the same thing. [Stories](../../Investor%20news/News/Stories.swift) finds out which ones belong together by comparing words, on the phone and without a language model:

- Common words are taken out, in each of the languages. What is left is cut to five letters, so that endings do not matter.
- Two headlines may only meet if they are less than 36 hours apart and share at least two words, one of them a name or a number.
- Rare words weigh more than common ones. The shared words must carry at least half the weight of the shorter headline.
- The same outlet never counts twice in one story.

A story then gets a score. Each outlet adds to it, more if the story is fresh and more if the outlet has it high on its own front page. Politics and world news weigh a little less than business, and culture less again, because this is an app for investors.

| One story, several outlets | Where the news comes from |
| --- | --- |
| <img src="../images/news/coverage.webp" width="240" alt="A sheet with every outlet's headline about one story"> | <img src="../images/news/outlets.webp" width="240" alt="The grid of outlets"> |

"Also in" opens the coverage: every outlet's own headline, in the order they came. The card shows the outlet that has a picture and carries the story highest.

## Spotting the companies

[StockNews](../../Investor%20news/News/StockNews.swift) knows the names of about 110 Danish companies and looks for them in the headlines. It minds capital letters and the Danish genitive, so that a company named like an ordinary word is not found everywhere. Culture is skipped. It is a list of words and it does miss sometimes. The known misses are written down in [testing.md](../testing.md).

What it finds is used in many places: the Stocks side, the news on a company page, [the media barometer](market.md#the-media-barometer) and Radar.

## Reading

<img src="../images/news/article.webp" width="240" align="right" alt="An article in the app">

An article opens at the outlet itself, in a web view, with its own page and its own paywall. The app takes the headline and the link, not the text. In the pictures the outlets are invented, so the sample articles are pages in the app.

**Free articles only** hides what is behind a paywall. If a story is paid at one outlet and free at another, the free one is shown.

**The reading list** keeps articles and HCA's reports for later. The page is saved on the phone and can be read without a connection. Mark a sentence and it goes to Highlights. A saved page is removed 30 days after it has been read and is never part of the backup.

**Play** shows the stories one at a time over the whole screen, the top five first. Swipe up for the next.

<br clear="all">

| Filter | Play | Reading list |
| --- | --- | --- |
| <img src="../images/news/filter.webp" width="240" alt="The filter with categories, sources and dates"> | <img src="../images/news/play.webp" width="240" alt="A story over the whole screen"> | <img src="../images/news/reading-list.webp" width="240" alt="The reading list with unread, read and highlights"> |

## Search

The search in this tab goes through the headlines that are loaded. The one in HCA and The market reaches further: companies, presentations, transcripts, research, comments and videos at once. It waits a third of a second after the last letter before it asks, and the last eight searches are kept on the phone.

<img src="../images/news/search.webp" width="240" alt="Search with results from several kinds of content">

## Which outlets

<img src="../images/news/sources.webp" width="240" align="right" alt="Choosing outlets and country">

Danish outlets are the default, and other countries can be chosen in the filter. With demo data on there are eight invented ones. With it off there are 48 real ones, picked by what their terms say. The list, with what each of them allows, is in [data.md](../data.md#the-outlets).

Each outlet can be switched off, and what you choose is kept on the phone.

<br clear="all">

## Where in the code

- [MarketNews](../../Investor%20news/News/MarketNews.swift): the outlets and the reading of feeds
- [NewsStore](../../Investor%20news/News/NewsStore.swift): what is loaded, chosen and kept
- [NewsPage](../../Investor%20news/News/NewsPage.swift): the page
- [ReadingList](../../Investor%20news/News/ReadingList.swift): saved articles
