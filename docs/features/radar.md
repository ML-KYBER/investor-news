# Radar

The fourth tab. You follow some companies, and Radar tells you what has happened to them: in a short briefing now, or over the past week, month or year.

| Today | The briefing | Your stocks |
| --- | --- | --- |
| <img src="../images/radar/briefing-card.webp" width="240" alt="Radar with the headline of the day's briefing"> | <img src="../images/radar/briefing.webp" width="240" alt="The full briefing with points and sources"> | <img src="../images/radar/your-stocks.webp" width="240" alt="Followed companies and what they are worth"> |

Everything here can be traced. Under each point is the source it came from, and a tap opens it.

## The briefing

The briefing changes with the hour.

| When                      | What it is about                                         |
| ------------------------- | -------------------------------------------------------- |
| Trading days before 9:00  | What has happened since the last close, and the day ahead |
| 9:00 to 12:00             | The morning                                              |
| 12:00 to 17:00            | The day so far                                           |
| After 17:00               | The day as it ended                                      |
| Weekends                  | What has come since the last close, and the week ahead   |

It has a headline, at most three points, one thing to watch and then sections: your stocks, results, the market, the calendar, the media and HCA. The headline, the points and their order are written by code from the facts. The model on the phone adds a few lines on what an announcement or a report says, when there is a text long enough to shorten. [on-device-ai.md](../on-device-ai.md) explains why it is split like that.

**What counts most** is a sum. An announcement that tells something new starts high, and a routine one low. A large move adds to it, and so does being from today. Your own companies weigh more than the rest of the market. After a day and a half the weight starts to fall, so old news makes room by itself.

**Two profiles** can be chosen in Settings. The investor gets the short version. The analyst gets the same facts in more depth, with figures and sectors. A switch for HC Andersen Capital's staff adds their clients as a section.

A finished briefing is kept for three hours, or a quarter of an hour if the model has not added to it. It is made again when the hour changes its kind, or when you change your companies, the profile or the language.

| The media in it | How it ends |
| --- | --- |
| <img src="../images/radar/briefing-media.webp" width="240" alt="Headlines about followed companies in the briefing"> | <img src="../images/radar/briefing-end.webp" width="240" alt="What comes next, at the end of the briefing"> |

## Week, month and year

| Week | Month | Year |
| --- | --- | --- |
| <img src="../images/radar/week.webp" width="240" alt="The past week for the followed companies"> | <img src="../images/radar/month.webp" width="240" alt="The past month"> | <img src="../images/radar/year.webp" width="240" alt="The past year"> |

The same pane can look back over seven days, a month or a year. It draws your companies as one curve against the C25 and lists what mattered in each of them.

- If you have entered how many shares you own, the curve is weighted by that. Otherwise all companies count the same, and the page says which it is.
- The history of a company is fetched once and kept for 13 months. After that only the new part is fetched.
- Headlines cannot be fetched backwards. The app collects them from the day you start using it, so the media part of the year fills up with time.

## Since last time

| On the front | All of it | The ledger |
| --- | --- | --- |
| <img src="../images/radar/since-last-time.webp" width="240" alt="What is new since the last visit"> | <img src="../images/radar/inbox.webp" width="240" alt="The inbox, gathered per company"> | <img src="../images/radar/ledger.webp" width="240" alt="Everything Radar has noted, with sources"> |

A list of what is new, gathered per company. If you have been away for more than half an hour, it is a new visit. A thing is read when you open it, and it can be marked unread again. The number on the tab is what is left.

<img src="../images/radar/upcoming.webp" width="240" align="right" alt="The next dates for the followed companies">

At the bottom are the sources with the time each was last asked, and the next dates for your companies.

A story that ten outlets have written about is one line, not ten. The ledger shows everything Radar has noted, also what did not make the briefing.

<br clear="all">

## Alerts

Off until you turn them on. There are eleven kinds, and each can be switched off by itself:

- a move of 5 % or more in a day, or a new high or low for the year
- a price level you have set yourself
- a company announcement
- results today, and results tomorrow
- managers trading their own share
- a change of 0.5 percentage points or more in the short positions
- a comment or a report from HCA
- unusually much in the media, and the same for HCA's clients

They are meant to be few. The first look after you turn them on is silent, so that you are not told about the past. At most five come at once: four, and a line about the rest. Price levels are always sent. What has been told is remembered for eight days and not told again.

There is no push server. The phone looks for itself, at most every 20 minutes, when iOS gives it time. An alert can therefore come late, and Radar is not a tool for trading by the minute.

## Your holdings

Number of shares and buying price are optional, and never leave the phone. With them, Radar shows what your stocks are worth, what moved the sum today and how it is spread. A page about risk works out how much the portfolio swings, its worst fall, and how closely it follows the C25. It needs at least 20 days of prices to say anything. Shares in other currencies than kroner are left out of the sum, and the page says so.

## Ask Radar

| A question | An answer |
| --- | --- |
| <img src="../images/radar/ask.webp" width="240" alt="The field for a question about a company"> | <img src="../images/radar/ask-answer.webp" width="240" alt="An answer with its sources below"> |

Ask in your own words, in Danish or English. The model on the phone looks things up in the same facts as the briefing, answers in a few lines and shows its sources. It needs Apple Intelligence. The answer is not checked by code the way the briefing is, so the sources are there to be read.

There are two shortcuts for Siri: one reads the briefing aloud, one opens Radar.

## Around results

From seven days before a company reports, Radar has a preview: the same quarter last year, how the share reacted last time, and the short positions. When the announcement is out, it turns into a scorecard with the figures from it, for four days. The figures are pulled out of the text on the phone and checked against it. The original is one tap away.

## Where in the code

- [Universe](../../Investor%20news/Radar/Universe.swift) and [UniverseBuilder](../../Investor%20news/Radar/UniverseBuilder.swift): facts and weights
- [Briefing](../../Investor%20news/Radar/Briefing.swift): what is picked, and the headline
- [PeriodRadar](../../Investor%20news/Radar/PeriodRadar.swift): week, month and year
- [RadarInbox](../../Investor%20news/Radar/RadarInbox.swift) and [RadarAlerts](../../Investor%20news/Radar/RadarAlerts.swift): what is new, and what is worth an alert
- [AskRadar](../../Investor%20news/Radar/AskRadar.swift): questions
