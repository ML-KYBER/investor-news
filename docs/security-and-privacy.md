# Security and privacy

The principle: the phone does the work, and what you do in the app stays on it. There is no server behind the app, no account to create, no analytics, no advertising, no tracking and no third-party package. The [privacy manifest](../Investor%20news/PrivacyInfo.xcprivacy) says the same in Apple's own form: no tracking and no collected data.

## What is stored, and where

Everything below is on the phone, in the app's own space.

| What                                                                           | Where                                         | How long                                       |
| ------------------------------------------------------------------------------ | --------------------------------------------- | ---------------------------------------------- |
| Settings, followed companies, recent searches, chart choices                   | Preferences                                   | Until you change them                          |
| Holdings (number of shares, buying price), your own estimates and price levels | Preferences                                   | Until you remove them                          |
| Answers from the sign-up form, name and email among them                       | Preferences                                   | Until "Forget sign-up details" under Account   |
| Briefings and summaries                                                        | Preferences                                   | The latest briefing, up to 600 summaries       |
| Headlines                                                                      | Cache                                         | 7 days                                         |
| Headlines about followed companies, for the media barometer                    | Application Support                           | Up to 400 days                                 |
| Saved articles, whole pages                                                    | Application Support, left out of the backup   | Until removed, or 30 days after they are read  |
| Results, histories, transcripts                                                | Cache                                         | Until they are replaced, or iOS needs the room |
| The briefing's headline and points, and followed companies, for the Radar widget | A container shared by the app and its widgets. The widget is not switched on and the app group is not set up in this build, so nothing is written | Until the next briefing |

Deleting the app removes it all. Apart from the caches and the saved articles, it is part of the phone's normal backup.

There is no Keychain in this build, because there is no secret to keep: no key, no token and no password. The two logins that would need one are [left out](hidden.md).

## What leaves the phone

The app only asks for things. It sends no form and no report. But a question can say something too, so this is what is in them:

- **To Inderes:** which companies to fetch, also those you follow, and the words you search for. There is no name, id or account with it.
- **To every host:** your IP address and the standard signature of an iPhone app, as with any website.
- **To an outlet:** opening an article loads the outlet's own page in a web view, with the outlet's own cookies and scripts. There its privacy policy applies, not this page. Saving an article loads it once more in the background.

These are never sent anywhere: holdings, estimates, price levels, answers from the sign-up form, questions to Ask Radar, and the briefing. The language model runs on the phone. See [on-device-ai.md](on-device-ai.md).

## Who it talks to

| Host                                                            | What for                                                  | When                         |
| --------------------------------------------------------------- | --------------------------------------------------------- | ---------------------------- |
| `www.inderes.dk`, and the addresses its pictures and files have | Companies, prices, announcements, research, presentations | Always                       |
| `videosync.fi` and its subdomains                               | Event pages, slides and films                             | When one is opened or on air |
| `hcandersencapital.dk`                                          | Whether Morgenbørs is on air                              | Weekday mornings             |
| `data-api.ecb.europa.eu`                                        | Currencies and euro area interest rates                   | When Market is loaded        |
| `api.statbank.dk`, `www.dst.dk`                                 | Danish interest rates and the calendar of statistics      | When Market is loaded        |
| `home.treasury.gov`                                             | American interest rates                                   | When Market is loaded        |
| `fred.stlouisfed.org`                                           | The oil price                                             | When Market is loaded        |
| `api.exchange.coinbase.com`                                     | The bitcoin price                                         | When Market is loaded        |
| The outlets' and podcasts' own hosts                            | Feeds, pictures, articles, sound                          | Only with demo data off      |

Announcements and reports can hold files and pictures from other places, such as the company's own news service. Every address in the code is `https`, and there is no exception to App Transport Security. The sources are described in [data.md](data.md).

## What it asks permission for

All three are off until you turn them on:

- **Notifications**, for reminders, alerts and the briefing. They are made on the phone. There is no push server.
- **Calendar**, for putting presentations in a calendar of their own, named "Investor news". Keeping a calendar of its own takes full access, so iOS asks for that. The app writes only to its own calendar. Turn it off, and it removes the dates it put there and nothing else. A calendar of yours with the same name is never taken over.
- **Live Activities**, for an event that is on air. They are updated by the app itself.

It never asks for location, contacts, photos, camera, microphone or permission to track.

In the background it asks iOS for a few moments now and then, to look for news and to build the briefing. iOS decides when, and may say no.

## Guards

- **Foreign text is shown as text.** Feeds are parsed for title, link, date, picture, category and paywall mark. The rest is ignored.
- **Articles stay in a browser view of their own.** An outlet's page has no way into the app.
- **Announcements and research** come from Inderes as HTML and are shown in a web view too. The only thing that page can tell the app is its height, and a link opens in a sheet of its own.
- **The model has no reach.** It can read facts through five tools and write text. It cannot open an address, send anything or change a setting, so an odd headline can at worst give an odd sentence.
- **The sign-up cannot be sent.** The function that would do it has no network call in it ([Videosync](../Investor%20news/Services/Videosync.swift)).
- **The tools for testing are in debug builds only.** The launch arguments that open a screen or dump the briefing are not in a release build.

## The limits

- Preferences are protected by iOS and the passcode, like the data of most apps. The app adds no encryption of its own, so someone with the phone unlocked in their hand can read your holdings.
- A backup of the phone holds them too. An encrypted backup is the better choice.
- Whoever runs one of the hosts can see that an IP address asked for something, and Inderes can see which companies it asked about.
- Scripts are not turned off in the web view for announcements and research. The app trusts Inderes there.
- The headlines and research come from others and are shown as they arrive. The app does not judge whether they are true.
- This is a repository to read and to build from, not an app under constant watch. No one outside has tested it for security.

## Found something?

If it could harm someone, report it privately under the repository's Security tab, "Report a vulnerability", and leave the details out of public issues. Anything else is welcome as an issue. Say what you did, what happened and which commit you used. Please do not try things out against Inderes, HC Andersen Capital or any other host the app talks to. They are not part of this repository.
