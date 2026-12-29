# Hidden parts

This repository is close to the whole app, but not all of it. Some parts open personal data, some use a stream or a page that belongs to someone who has not said yes, and some show other people's trademarks. They are left out of every commit, so there is nothing to find in [the history](#in-the-history).

Each has a stand-in, so every screen can be tried. Where a stand-in is a sample, the screen says "Demo data". Turn demo data off in Settings, and most of these parts say "This part is not in the repository" instead. How the samples are made is in [demo-data.md](demo-data.md).

| Part                         | Why it is hidden                       | What stands in                       | With demo off   |
| ---------------------------- | -------------------------------------- | ------------------------------------ | --------------- |
| Event statistics and login   | Personal data, a supplier's own system | Invented sign-ups in the real report | A note          |
| Event sign-up                | Real guest lists                       | The real form, answered on the phone | The same        |
| Inderes login                | Works on a reader's personal session   | An invented account                  | A note          |
| Live TV channels             | The broadcasters' streams              | Six invented channels, silent clips  | A note          |
| A daily investment show      | Another publisher's page               | An invented show                     | A note          |
| Members of the share indexes | The exchange's page                    | A list with its date                 | The same        |
| Some of the outlets          | Terms that do not clearly allow it     | 48 outlets that remain               | The 48 are live |
| Media logos                  | Other people's trademarks              | Drawn tiles                          | The same        |
| The Morgenbørs cover         | A photo of real people                 | A drawing                            | The same        |

## Event statistics and the event platform login

**What it does.** Staff at HC Andersen Capital sign in to the event platform inside the app. The statistics page then shows who signed up for a presentation, how the sign-ups came in day by day, which organisations they come from, and who watched live or later. It exports a PDF report and a CSV file, and the staff briefing counts the sign-ups for the week ahead.

**How it was made.** The platform's own sign-in page in a web view, a session kept in the Keychain, and a small client that reads the list for one event and turns it into the model behind the page.

**Why it is hidden.** The list is personal data about people who signed up for something else than being in an app on GitHub. The client would also describe a supplier's internal system.

**What stands in.** The model, the charts, the list and both exports are the real code ([RegistrationReport](../Investor%20news/HCA/RegistrationReport.swift), [StatisticsView](../Investor%20news/HCA/StatisticsView.swift)). The people are invented by [SampleRegistrations](../Investor%20news/Demo/SampleRegistrations.swift). On a real presentation the page is called "Sample presentation", on screen and in the exports, so invented attendance is never tied to a real company. The countries and the live audience by minute were added for the samples. The original does not have them.

## Event sign-up

**What it does.** The form asks the questions the event asks, sends the answers and marks the presentation as signed up.

**How it was made.** The form is built from the event's own fields, and one request sends it.

**Why it is hidden.** Trying an app from GitHub should not put anyone on a real guest list.

**What stands in.** The real form, on real events. The last step waits a moment and answers yes on the phone, with demo data on or off. The form says so: "This build never sends a sign-up. Your answers stay on this iPhone." To attend for real, sign up on the event's own page.

## Inderes login

**What it does.** A reader signs in with an Inderes account, and the companies they follow there join Radar and stay in step. The code was finished, but the original never opened it to readers: the button said that it was coming soon.

**How it was made.** Inderes' own login page in a web view with a cookie store of its own. After that the app reads the name and the followed companies from the session.

**Why it is hidden.** It works on a person's own session and not on an interface made for apps. That is something to agree on first, not to publish.

**What stands in.** The account page and the sync are the real code. [SampleInderes](../Investor%20news/Demo/SampleInderes.swift) holds one invented account that follows six real companies. There is no password field and no web view.

## Live TV channels

**What it does.** Eight live finance and news channels from international broadcasters, with a mini player, full screen and AirPlay.

**How it was made.** A list with name, colour, group and stream, played by one shared player.

**Why it is hidden.** The streams belong to the broadcasters.

**What stands in.** The grid and the player are the real code. [SampleChannels](../Investor%20news/Demo/SampleChannels.swift) has six invented channels with drawn posters and two short clips without sound.

## A daily investment show

**What it does.** The newest episodes of a Danish investment show from another publisher, as video when there is one, otherwise as a podcast.

**How it was made.** A reader for the publisher's page, with the podcast feed behind it.

**Why it is hidden.** It reads a page whose owner has not said yes.

**What stands in.** Five invented episodes under the name "Sample show", in [LiveShows](../Investor%20news/Markets/LiveShows.swift).

## Members of the share indexes

**What it does.** The current members of the leading indexes in Copenhagen, Stockholm and Helsinki.

**How it was made.** A reader for the exchange's index page that steps back a day at a time until it finds a list.

**Why it is hidden.** The page is not offered as open data.

**What stands in.** For Copenhagen a list of the 25 members in the code, with its date under the board. It has to be updated by hand twice a year. For Stockholm and Helsinki the 30 and 25 largest companies by market value, which is close to the index but not the same.

## Outlets, logos and pictures

**Outlets.** The original follows more outlets than this one. Before anything was published here, the terms were checked: read closely for the 25 largest, searched for the rules that matter for the smaller ones. Outlets whose terms do not clearly leave room for it were left out, and so were those whose terms could not be read. The 48 that remain, with what their terms say, are in [data.md](data.md#the-outlets).

**Logos.** The original shows the outlets' logos. Here [LogoTile](../Investor%20news/News/NewsRows.swift) draws a tile in the outlet's colour with its name or initials. HC Andersen Capital's own logo stays, with consent.

**The Morgenbørs cover.** The original has a photo of the hosts. Here it is a drawing without people. The pictures of the single episodes come live from Inderes and can still show hosts and guests.

**News and podcasts while demo data is on.** The code is here in full, so this part is not hidden, only asleep. A first look or a screenshot should not carry another publisher's headlines, so samples stand in until demo data is turned off.

## Kept after thought

These could have been left out too. They stayed, for these reasons:

- **Live feeds on the reader's own device.** With demo data off, the phone fetches the outlets' feeds itself, the way any feed reader does. The headlines go from the outlet to one reader. There is no server in between that collects them, and an article opens at the outlet.
- **Top stories.** Six outlets have a feed for their front page, and the order in it helps decide what is a top story. It is a feed they publish for readers, and none of the 48 forbids it in `robots.txt`. No front page is scraped.
- **Real event pages.** Presentations are played from their public pages, the ones anybody can open from HC Andersen Capital's calendar. The app reads them and sends nothing back.
- **Calls to Inderes.** Most of the app is built on them. They need no key and no login, and they are here with consent.
- **Whether Morgenbørs is on air.** One small question to HC Andersen Capital's own website, and only in the hours when the answer can be yes.
- **Official figures.** Central banks and statistics offices publish them to be used. Two of the market prices are less clear, and [data.md](data.md#open-points) says so.
- **Podcast feeds.** They are published so that apps can play them. The sound comes from the publisher's own address, so a play counts as theirs.

## In the history

The app was made in private. The commits up to 29 December were put together afterwards from the log of the work, and each one holds the files as the log shows them at that time. They differ from what was there in three ways:

- **Nothing hidden.** The hidden parts are missing from every commit, and so are pictures that were replaced later. The older commits can be read and compared, but most of them do not build.
- **One name.** The app had a working name until 29 December. The commits use the name it has now.
- **The first version is one commit.** The log starts after it.
