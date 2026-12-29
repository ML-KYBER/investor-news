# HCA

The second tab shows what HC Andersen Capital makes: presentations with listed companies, a daily morning show, and research. The content comes from Inderes, where it is published, and is used with consent.

| Presentations | Research | A single event |
| --- | --- | --- |
| <img src="../images/hca/presentations.webp" width="240" alt="The next presentation with a countdown and the ones after it"> | <img src="../images/hca/research.webp" width="240" alt="The newest report and a grid of older ones"> | <img src="../images/hca/event-upcoming.webp" width="240" alt="The page of an upcoming presentation"> |

The switch at the top chooses between **Presentations** and **Research**. Under "More" are the transcripts, the other research houses and the team. Reports from other houses are marked, so that nobody takes them for HCA's.

<img src="../images/hca/other-research.webp" width="240" alt="Research from other houses, marked as such">

## An event, before, during and after

The page of a presentation changes with the clock.

- **Before**, it counts down. You can put the event in the calendar, share it, or ask for a reminder five minutes before. If the event is moved, the reminder moves too.
- **At the start**, the button turns into "Watch live" by itself.
- **After**, the same page has the recording with chapters and, when there is one, the transcript.

The sign-up form is there and can be filled in, but this version never sends it, and the form says so. The answers stay on the phone, and Settings has a button that forgets them.

| Sign-up | Recording | Chapters |
| --- | --- | --- |
| <img src="../images/hca/sign-up.webp" width="240" alt="The sign-up form, marked as a sample"> | <img src="../images/hca/event-recording.webp" width="240" alt="The page of a recorded presentation"> | <img src="../images/hca/event-chapters.webp" width="240" alt="The chapters of a recording"> |

## The player

<img src="../images/hca/player.webp" width="240" align="right" alt="The film with its slides below">

The film is on top and the slides below. The slide follows the film. Tap another slide, and the film jumps to it.

During a live event the player asks for the current slide every ten seconds. When the event is over it plays to the end and then changes to the recording.

Morgenbørs, the morning show, has no fixed page to wait for. On weekday mornings from 8 to 12 in Copenhagen the app asks whether it is on air, at most every 45 seconds. It takes two answers of "no" in a row before the show is taken off the screen, so that one bad answer does not cut it.

<br clear="all">

## Transcripts

<img src="../images/hca/transcripts.webp" width="240" align="right" alt="The latest transcripts and a field that searches in all of them">

Many webcasts have a transcript, and one field searches in all of them at once. That way you can find every call where a word was said.

<br clear="all">

Inside one there is more than the text:

| In short | Key quotes | The whole text |
| --- | --- | --- |
| <img src="../images/hca/transcript.webp" width="240" alt="A call in short, with tone and expectations"> | <img src="../images/hca/transcript-quotes.webp" width="240" alt="Key quotes with the time they were said"> | <img src="../images/hca/transcript-text.webp" width="240" alt="The full transcript"> |

- **The call in short** is written by the model on the phone, from the transcript alone.
- **Key quotes** are picked by the model and checked by code. A quote must be in the transcript word for word and be at least 20 characters long, or it is not shown. A tap plays the film from there.
- **Questions and answers** are found by code. Whoever speaks in the first quarter of the call is taken to be the management, and a question from somebody else after the first fifth starts an exchange. At most twelve are shown.

Without Apple Intelligence the text, the search and the questions remain. The call and its quotes in the pictures belong to Tindvik Energi, which does not exist.

## Event statistics

| The event | The people |
| --- | --- |
| <img src="../images/hca/statistics.webp" width="240" alt="Registrations, attendance and the live audience by the minute"> | <img src="../images/hca/statistics-people.webp" width="240" alt="Companies, countries and registrants"> |

For a presentation the app can show how many signed up and how many came, the live audience minute by minute, and which companies and countries they came from. It can be exported as a PDF or a table.

All of it is invented here. The original reads it from a closed system behind a login, and [hidden.md](../hidden.md) says what was taken out and why.

## Trying it without waiting

"Sample events" on the page holds an upcoming call and a recorded one, so that every state can be seen at any time of the day.

<img src="../images/hca/sample-events.webp" width="240" alt="The sample events, marked as demo data">

## Where in the code

- [`HCA`](../../Investor%20news/HCA): the tab, the event page, the player and the transcripts
- [Videosync](../../Investor%20news/Services/Videosync.swift): slides, chapters and film
- [Reminders](../../Investor%20news/App/Reminders.swift): reminders that follow the event
