# Demo data

The app starts with demo data on. Everything in it can be tried without an account, and a screenshot never shows another publisher's headline or a real person's sign-up.

**The rule: only what is not in this repository, or belongs to someone who has not said yes, is a sample.** Everything else is live. Two more rules follow from it:

- **A sample is marked.** It carries a small "Demo data" badge where it is shown.
- **Nothing is invented about a real company.** A sample headline about one is made from a figure or an announcement the app has just fetched. Invented stories are about invented companies.

## Sample or live

| Part                                                 | Demo on                              | Demo off     |
| ---------------------------------------------------- | ------------------------------------ | ------------ |
| Prices, companies, statements, estimates             | Live, plus one invented company      | Live         |
| Announcements, short positions, insider trades       | Live                                 | Live         |
| Research, presentations, Morgenbørs, transcripts     | Live, plus sample events             | Live         |
| Interest rates, currencies, oil, statistics calendar | Live                                 | Live         |
| News                                                 | Eight invented outlets               | 48 real ones |
| Podcasts                                             | Three invented, silent               | 13 real ones |
| TV channels and the daily show                       | Invented, silent                     | A note       |
| Event statistics                                     | Invented people                      | A note       |
| Inderes account                                      | One invented account, real companies | A note       |
| Event sign-up                                        | The real form, never sent            | The same     |

What the notes stand for is in [hidden.md](hidden.md).

## Switching

- **In the app:** Settings, "Demo data". It takes effect at once. News and podcasts are loaded again, a sample channel that is playing stops, and the sample account is signed out.
- **When it is started:** `-demoData 0` turns it off for that launch and `-demoData 1` turns it on.

```
xcrun simctl launch booted io.github.ml-kyber.investornews -demoData 0
```

The switch is one value, `Demo.isOn` in [Demo](../Investor%20news/Demo/Demo.swift). The parts that have a sample ask it, and they are few: the samples come in where the live data would have, so the screens behind do not know the difference.

## How the samples are made

**News.** [SampleNews](../Investor%20news/Demo/SampleNews.swift) has eight invented outlets in Denmark, Sweden, Norway, Finland, Britain and the United States. Their addresses end in `.example`, which can never be a real site. The headlines come from four places:

- the largest price moves among the Danish shares right now, written as the figure and nothing more
- the market: the C25, currencies, bitcoin and the Danish deposit rate
- the titles of the last week's company announcements
- short stories from [SampleStories](../Investor%20news/Demo/SampleStories.swift) about three invented companies or a general subject, in Danish and English

No headline about a real company gives a reason for a move, since that would be made up. The same day gives the same headlines, so two screenshots agree. The rest is the real code at work on them: the grouping into stories, the spotting of company names, the media barometer and "Why is the stock moving?". An article opens as a page in the app that says where its figure comes from and leads to the real company or announcement.

**A company.** [SampleCompany](../Investor%20news/Demo/SampleCompany.swift) is Tindvik Energi, with six years and eight quarters of figures. The base figures are written by hand. Every margin, multiple and figure per share is calculated from them, so they agree with each other. It can be chosen in the tools for statements, valuation, estimates and transcripts. It is not in search and cannot be followed, so nobody meets it by accident among the real ones.

**Two events.** [SampleEvents](../Investor%20news/Demo/SampleEvents.swift) has one that is over and one to come.

- The recording is Tindvik's third quarter: six slides, chapters, a transcript and statistics. The film is a short silent clip repeated to the length of the call. The [transcript](../Investor%20news/Demo/SampleTranscript.swift) was written for the demo, and its times are worked out from the number of words. The model on the phone writes the summary, the quotes and the tone from it, as it does for a real call.
- The other is always on a Monday at 10, at least a day ahead, so the countdown, the reminder and the form have something to work on. `-sampleLive 1` puts it on air.

**Sign-ups.** [SampleRegistrations](../Investor%20news/Demo/SampleRegistrations.swift) puts 20 first names and 14 last names together, with addresses at `example.com` and kinds of organisation instead of names of companies. The numbers are drawn from the id of the event, so one event always shows the same people. The exports are the real ones, so a PDF or a CSV made here holds only samples.

**An account.** [SampleInderes](../Investor%20news/Demo/SampleInderes.swift) is one invented reader who follows six real companies. Their names and logos are fetched live.

**Channels, podcasts and the show.** Invented names, drawn posters, two short clips without a sound track and three silent sound files.

The invented names were looked up on the web on 29 December 2026, and none of them was found in use. If one is yours, or comes to be, open an issue and it is changed.

## Going straight to a screen

In a debug build `-open` leads to one screen, which is how the pictures are taken:

```
xcrun simctl launch booted io.github.ml-kyber.investornews -language en -open event/sample-recording
```

| Argument                                                | Screen                               |
| ------------------------------------------------------- | ------------------------------------ |
| `-open event/sample-recording`, `event/sample-upcoming` | The two sample events                |
| `-open player`, `signUp`, `statistics`                  | Player, form and statistics for them |
| `-open transcript/sample-tindvik`                       | The transcript                       |
| `-open valuation`                                       | The valuation of the sample company  |
| `-open account/sample`                                  | The account, signed in               |
| `-open article/story`, `article/move`                   | A sample article                     |
| `-open channel/1` to `channel/6`                        | A sample channel                     |
| `-open coverage`, `barometer`, `sources`                | Pages under News                     |

`-atEnd` opens a screen scrolled to its end, and `-language en` or `da` sets the language.

## The limits

- Live data makes the demo different from day to day. On a quiet day there are fewer price headlines.
- Without a network only the invented stories, the sample company and the sample events are left.
- The sample figures are plausible, not modelled on anyone. Nothing can be learned from them about a real company.
- Real presentations and episodes of Morgenbørs are live also with demo data on, so real hosts and guests can be seen in them.
