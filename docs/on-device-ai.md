# On-device AI

The app writes with the language model that is built into the iPhone, through Apple's Foundation Models framework. There is no server behind it. Nothing the model reads or writes leaves the phone.

The model is small, and it is good at one thing here: saying in fewer words what a text already says. It is not good at knowing things, at counting or at judging what matters. The whole design follows from that.

**The rule: code builds the facts, the model only writes words.** Code decides what is news, in which order, with which numbers and from which source. The model gets finished text and shortens it. If it fails, is missing or is switched off, the page is still there, put together from the data.

## From data to briefing

1. [UniverseBuilder](../Investor%20news/Radar/UniverseBuilder.swift) turns everything the app has loaded into facts. A fact is one line of text with a kind, a source, a date, a weight and the companies it concerns ([Facts](../Investor%20news/Radar/Facts.swift)). There are 21 kinds, among them a price move, an announcement, a results day, a short position and a headline.
2. Every fact belongs to a ring: the companies you follow, HC Andersen Capital's clients, or the market. That decides how close to the top it can come.
3. `BriefingPlanner` in [Briefing](../Investor%20news/Radar/Briefing.swift) picks and orders the facts and writes the headline, the points, the sections and the thing to watch. That is plain code with fixed sentences, so a number goes from the source to the screen without passing a model.
4. Only then is the model asked, and only for the digests: a few short points on what an announcement or a report says. They are checked, and shown with their source.

Even "Why is the stock moving?" is code. [MoveExplanation](../Investor%20news/Radar/MoveExplanation.swift) goes through the possible reasons in a fixed order: the company's own announcement, an ex-dividend day, a results day, the media, the day after results, the sector. If nothing fits a move of 3 % or more, it says "Nothing new found". The model may shorten the announcement behind the answer. It never picks the answer.

## Where the model is used

| Where                      | What it gets                                        | What it writes                                                | What is checked                                                                          |
| -------------------------- | --------------------------------------------------- | ------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| Key points                 | The first 4,500 characters of one text              | Three short points                                            | Length, repeats, every number. Under two good points and nothing is shown                |
| Summary of a long text     | The text in parts of 4,500 characters, at most ten  | Two to four points per part, then three to five for the whole | The same, for each part and again for the whole                                          |
| Key figures in results     | The announcement                                    | Figure and change, copied as written                          | Every number. A change that is not in the text is dropped                                |
| Guidance in results        | The announcement                                    | What the company expects, and whether it was changed          | The numbers must stand in a sentence that looks ahead                                    |
| Quotes from a transcript   | The first 9,000 characters                          | Quotes                                                        | Each quote must be in the transcript word for word. Code then finds the speaker and time |
| Tone of a presentation     | The first 6,000 characters                          | Confident, neutral or cautious, and a reason                  | Only those three words are possible. The reason is checked for length alone              |
| Explanation of a valuation | Eight or nine lines from a calculation done in code | Three sentences                                               | Every number and the length. Two tries, then nothing                                     |
| Ask Radar                  | Facts it fetches with five tools                    | A short answer                                                | The sources are shown. The answer itself is not checked                                  |

The code is in [Summaries](../Investor%20news/Radar/Summaries.swift), [EarningsRadar](../Investor%20news/Radar/EarningsRadar.swift), [Transcripts](../Investor%20news/HCA/Transcripts.swift), [Valuation](../Investor%20news/Companies/Valuation.swift) and [AskRadar](../Investor%20news/Radar/AskRadar.swift).

Three choices are the same nearly everywhere:

- **A form instead of free text.** The model fills in a Swift type (`@Generable`), so three points are three strings and a tone is one of three words. There is nothing to parse and no room for an introduction. The valuation text and Ask Radar are the two that write freely.
- **Low temperature.** 0.1 to 0.2. The same announcement should not get a new story each time.
- **Once per text.** A finished summary is stored on the phone, up to 600 of them, and read from there the next time.

Ask Radar works the other way round from the rest. You ask, and the model chooses which of five tools to call: facts about a company, facts about the market, the calendar, the news, or research from HC Andersen Capital. Each tool searches the same facts as the briefing and returns numbered lines. The model cites them as `[F12]`, and the app takes the marks out and shows the sources under the answer. If it cites nothing, the app lists the first facts the tools returned.

## The number check

A wrong figure does more harm than a clumsy sentence, so every number the model writes is looked up in the text it was given:

```swift
static func isConsistent(_ text: String, with facts: [String]) -> Bool {
    let known = Set(facts.flatMap { numbers(in: $0) })
    return numbers(in: text).allSatisfy(known.contains)
}
```

A sentence with a number that is not in the source is thrown away. It is not repaired and the model is not asked to explain itself. If too little is left, the app shows no summary.

**The flaw it had.** The first version joined the source into one long string and asked whether it contained the number. That looks right, until you see that "5" is contained in "15". A source that said 15 % let the model write 5 %. Now both sides are split into whole numbers first, and the numbers are compared.

| The source says                  | The model writes             | First version | Now     | Right? |
| -------------------------------- | ---------------------------- | ------------- | ------- | ------ |
| Revenue rose 15%                 | Revenue rose 5 %             | passes        | stopped | yes    |
| Revenue of DKK 5,260 million     | Omsætning på 5.260 mio. kr.  | passes        | passes  | yes    |
| Revenue of DKK 5,260 million     | Revenue of 5.3 billion       | stopped       | stopped | strict |
| Revenue rose 19%, profit fell 3% | Profit rose 19%              | passes        | passes  | **no** |
| Revenue rose 5%                  | Revenue rose fifteen percent | passes        | passes  | **no** |

Point and comma count as the same sign, because a Danish summary of an English text has to swap them. The third row is a fair rounding that is lost, which is a price worth paying. The last two are why the check is a net and not a proof.

## What went wrong first

The first version did what most people would try. The model got all the facts and was asked to write the whole briefing: a headline, three to five points and one thing to watch. It read well. It was also wrong in ways that are hard to see:

- **An appointment became a departure.** The announcement said that somebody had been given a job. The briefing said that the person was leaving.
- **Growth became a share price.** A company had grown by 19 %. The briefing said that the share had risen by 19 %. The number was right, so no number check would have caught it.
- **Neighbours got mixed.** One company was given the valuation of the next one on the list.
- **The examples came back.** Sentences from the instructions turned up in the briefing as if they were news.
- **The form slipped.** Numbers written as words, stray markdown, and now and then the wrong language.

Instructions can ask a model to be careful. They cannot make sure of it. So the order was turned around: facts, choice, order, headline and points went into code, and the model kept the one task where it can be checked against a single text. Most of these mistakes have no way in any more. The model never sees two companies at once in a digest, and it is never asked what moved the price.

Two smaller ones came later:

- **Themes.** The model was asked to tag headlines by theme. The variant of the model made for tagging returned nothing, and the general one was wrong about half the time. The themes are now lists of words in [Themes](../Investor%20news/Radar/Themes.swift). That is duller, and it is right far more often.
- **Guidance.** A figure for the year so far was read as what the company expected of the whole year. Now the figure must stand in a sentence that looks ahead. Expectations are often a list under a line that ends in a colon, so the line above is read together with each item.

## Trying it

Reading one good answer tells you nothing about a model. [BriefingHarness](../Investor%20news/Radar/BriefingHarness.swift) builds the real briefing on real data in debug builds and prints everything, so facts and text can be compared line by line:

```
xcrun simctl launch --console-pty booted io.github.ml-kyber.investornews -briefingDump -english
```

| Argument                            | What it does                       |
| ----------------------------------- | ---------------------------------- |
| `-briefingDump`                     | Runs, prints and closes the app    |
| `-english`                          | Adds English to Danish             |
| `-english -onlyEnglish`             | English alone                      |
| `-only-investor` or `-only-analyst` | One profile instead of all of them |

Every line starts with `HARNESS` and is JSON: whether the model is available, each fact with its id, kind, ring, source, date and weight, then the finished briefing with the time it took. No program here knows that an appointment is not a departure, so a person has to read the output beside the announcements.

## Without the model

The model needs an iPhone with Apple Intelligence, switched on, and a language it can write. The app checks that before each use. Without it the briefing still has its headline, points, sections and sources, and a line says why the rest is missing. Summaries, quotes and tone are then left out, and Ask Radar says what it needs. Nothing is sent to a server instead.

## The limits

- **A right number in the wrong place passes.** The check knows that 19 % is in the text, not that it belongs to revenue. It does not see unit, sign or direction either, and it lets "1.234 billion" pass for "1,234 billion".
- **Numbers in words are not seen**, and a small number is easily in a long text by chance.
- **Nothing checks a claim without a number.** An appointment turned into a departure can still happen inside a digest. It is less likely with one short text than with a page of facts, and the source is one tap away.
- **Raised, lowered or kept** is the model's own reading of the guidance. Only the figure is checked.
- **The reason for a tone is not checked against the transcript**, and the tone is an impression of the opening, not of the whole call.
- **Ask Radar's answers are not checked.** The model is told to use only what the tools return, and that is an instruction, not a guard. The sources under the answer are there to be read.
- **Long texts are cut.** Key points see the first 4,500 characters, a summary the first 45,000 or so.
- **No test judges the writing.** That takes a person and the harness. A new version of iOS can bring a new model that behaves differently.

None of it is advice. The model is told not to recommend buying or selling, and anything that matters should be read in the original.
