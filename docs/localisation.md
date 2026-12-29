# Localisation

The app is in Danish and English, and one switch in Settings changes it while it runs. A reader whose phone has Danish as its first language starts in Danish. Everybody else starts in English.

<p>
<img src="images/market/pulse-danish.webp" width="250" alt="The market tab in Danish: 2.024,89 with a decimal comma">
<img src="images/company/page-danish.webp" width="250" alt="A company page in Danish">
<img src="images/radar/briefing-danish.webp" width="250" alt="The morning briefing in Danish">
</p>

## Where the texts are

English is the source. The English sentence in the code is the key, and the Danish one stands beside it in a string catalog.

| Catalog                                                             | Entries | What                             |
| ------------------------------------------------------------------- | ------: | -------------------------------- |
| [The app](../Investor%20news/Localizable.xcstrings)                 |   1,382 | Every text on a screen           |
| [The widgets](../Investor%20news%20widgets/Localizable.xcstrings)   |      25 | Widgets and Live Activities      |
| [Siri](../Investor%20news/AppShortcuts.xcstrings)                   |       4 | What one can say                 |
| [The system](../Investor%20news/InfoPlist.xcstrings)                |       3 | The name, and why it asks for the calendar |

About 40 texts change with a number, such as "1 new thing" and "3 new things".

[A test](testing.md) goes through the catalogs. A text without a Danish version makes it fail, and so does a translation that has lost a placeholder. When it was first run it found eight.

## Two languages in one run

An iPhone app normally follows the phone, and the choice is made before it starts. Here it is a setting, so a phone in English can hold a Danish app, and the other way round.

The choice is one value, `language`, which becomes a locale for every screen ([AppSettings](../Investor%20news/App/AppSettings.swift), [MyApp](../Investor%20news/App/MyApp.swift)). SwiftUI looks up its texts by that locale. Three kinds of text do not get it by themselves:

- **What iOS draws.** The tab bar kept showing "Today" in a Danish app. Such a text is looked up in code and handed over finished.
- **Sentences built in code**, as in the briefing. They go through [Localizer](../Investor%20news/Radar/Localizer.swift), which carries the locale along.
- **Notifications and Live Activities.** They are written when the screen is closed, so the language goes with them.

## Numbers and dates

They are formatted, never put together by hand:

|              | English      | Danish       |
| ------------ | ------------ | ------------ |
| An index     | 2,024.89     | 2.024,89     |
| A change     | +1.19%       | +1,19 %      |
| An amount    | DKK 16,995.00 | 16.995,00 kr. |
| A time       | 17:00        | 17.00        |

The number check on the model's sentences has to know this: it treats point and comma as the same sign. See [on-device-ai.md](on-device-ai.md#the-number-check).

## What others wrote

- **Announcements** often come in both languages at the same second. The app shows the one in the reader's language and drops its twin. If there is only one, that one is shown.
- **Headlines** stay in the outlet's own language. With another country chosen, a small tag says which language it is.
- **Research and presentations** are in the language they were made in.
- **Summaries** follow the app. The model gets its instructions in the reader's language and is told what the text is written in. From English to Danish the figures are turned around too: 5.3 becomes 5,3, and a billion becomes a milliard.

## Danish habits

- The gainers and losers of a day are "Stiger" and "Falder", what the shares do, and not the nouns a dictionary gives.
- Å comes last. The list of companies has Æ, Ø and Å as letters of their own.
- A long compound is not to be broken in the middle. The heading of a company page measures the longest word and sets its size after it.

## Not done

- The widgets, the calendar question and what one says to Siri follow the phone and not the choice in the app. iOS decides that.
- The hours under the day's chart on the market tab follow the phone too. In a Danish app on an English phone they say "9 AM", as in the picture above.
- The language of a summary is the language it was made in. Another language gives a new one.
