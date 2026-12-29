# Settings and first run

## The first start

| Welcome | What it does | Set it up | What it may do |
| --- | --- | --- | --- |
| <img src="../images/settings/welcome-start.webp" width="180" alt="The first welcome page"> | <img src="../images/settings/welcome-radar.webp" width="180" alt="The welcome page about Radar"> | <img src="../images/settings/welcome-set-up.webp" width="180" alt="Choosing companies and habits"> | <img src="../images/settings/welcome-permissions.webp" width="180" alt="Notifications, Live Activities and calendar"> |

Four pages, and they can be skipped.

The third is the one that matters. You pick a few companies, and Radar has something to say from the first minute. Here you also choose whether the app opens on all news or on stocks, and whether paid articles should be hidden.

The fourth says what the app would like to do, and why. iOS asks its own question only after you have switched something on, so nobody meets a system dialogue without knowing what it is about. Everything can be left off.

After that a few small tips turn up where they are of use, one at a time: the switch in the title, the filter, the chart tools and price alerts. The tour can be seen again from Settings, and then the tips come back too.

## Settings

| Data and stocks | The rest | Your stocks |
| --- | --- | --- |
| <img src="../images/settings/settings.webp" width="240" alt="Settings with the switch for demo data"> | <img src="../images/settings/more.webp" width="240" alt="Notifications, appearance and language"> | <img src="../images/settings/your-stocks.webp" width="240" alt="Editing the list of followed stocks"> |

- **Your stocks** can be sorted, removed and added to. The list is used by Radar, the Stocks side of News and the calendar.
- **Calendar** puts results days, general meetings, dividends and the presentations you have signed up for in a calendar named "Investor news". If a date moves, the calendar follows. Switch it off, and the dates the app put there are removed. The calendar itself stays, with anything you have added to it. If the dates cannot be removed, the app says so.
- **Free articles only** hides articles behind a paywall.
- **Demo data** changes between the invented samples and the real sources. It works at once, without a restart. [demo-data.md](../demo-data.md) shows what changes.
- **Alerts** and the **morning and evening briefing** are described under [Radar](radar.md#alerts), and **Live Activities** on [their own page](widgets-and-live-activities.md).
- **Appearance** is light, dark or as the phone.
- **Language** is Danish or English and changes at once. The first choice follows the phone.
- **Where the data comes from** names the sources.

## The account

| The account | The login | With demo data off |
| --- | --- | --- |
| <img src="../images/settings/account.webp" width="240" alt="The profile and the sample account"> | <img src="../images/settings/login.webp" width="240" alt="Login with a sample account"> | <img src="../images/settings/hidden-account.webp" width="240" alt="The notes that stand in for the logins"> |

The app needs no account. The page holds:

- the profile, investor or analyst, which decides how deep [the briefing](radar.md#the-briefing) goes
- a switch for HC Andersen Capital's staff, which adds their clients to it
- a login with an invented Inderes account, whose six companies are put in your Radar
- a button that forgets what you have written in the sign-up form

With demo data off, notes stand where the two real logins were. [hidden.md](../hidden.md) tells what they did.

## Where in the code

- [Welcome](../../Investor%20news/App/Welcome.swift) and [Tips](../../Investor%20news/App/Tips.swift): the first start
- [SettingsView](../../Investor%20news/App/SettingsView.swift) and [AccountView](../../Investor%20news/App/AccountView.swift): the choices
- [CalendarSync](../../Investor%20news/App/CalendarSync.swift): the calendar
- [OwnCalendar](../../Investor%20news/App/OwnCalendar.swift): which calendar is the app's own, and what it may remove
