# Accessibility

What the app does today and where it falls short. The page comes from the code and the screenshots. It is not a formal audit, and the app has not been through one.

## Text size

Nearly all text uses Apple's text styles and grows with the size chosen on the phone. A company's name is measured first, so a long Danish word is made smaller and not broken in the middle.

<p>
<img src="images/market/pulse-large-text.webp" width="250" alt="The market tab with large text: the lines wrap and nothing overlaps">
<img src="images/hca/event-upcoming-large-text.webp" width="250" alt="An event with large text, countdown and all">
<img src="images/news/top-stories-large-text.webp" width="250" alt="Top stories with large text, where the small cards cut their headlines short">
</p>

The pictures show the largest of the ordinary sizes. What they also show:

- The big figures are a fixed 44 points. They are large enough to read, but they do not grow.
- Tiles, captions and small cards often keep a text to one line. It is made a little smaller first, then cut, as in the two small stories above.
- Hardly anything is rearranged at the five accessibility sizes. A grid of two columns stays a grid of two columns.

## VoiceOver

- **Buttons with only a symbol have a name**: tools, search, filter, alerts, share, close.
- **What is chosen is said.** Chips, periods and the two titles that switch a page carry the selected trait.
- **Up and down are in the text.** A change always has its plus or minus, so it is heard and not only seen.
- **Some pictures are read as a sentence.** The bars for earlier results days say: "The last 8 reports moved the share ±4.2% on the day on average."
- **Decoration is silent**: outlet tiles, range bars, the scenes in the welcome pages.
- **A gesture has another way in.** Holding the News tab plays the top stories. The same is a button on the page and a named action for VoiceOver.
- **New and unread** in Radar are a dot to the eye and a word to the ear.

What is missing:

- Charts have no description of their own. The day's chart of an index is hidden from VoiceOver, since the figure and the lines below say the same. The others are left to what Swift Charts does by itself.
- Where today's price lies between the year's low and high is only drawn. The two ends are read, the position is not.

## Not by colour alone

A move has a sign and most often a triangle or an arrow besides its colour. The lines under an index begin with a symbol. In Radar a new row has a filled dot, an unread one a ring and a read one none.

Two places lean on colour: the line of a chart, which is green or red, and the grid of valuations, where a legend explains the two shades.

## Contrast

Worked out from the colours, by the formula in WCAG. Ordinary text should have 4.5, large text and symbols 3.

| What                                                       | Light | Dark |
| ---------------------------------------------------------- | ----: | ---: |
| Links and chosen chips against the page                    |  15.4 |  9.1 |
| White on the briefing card                                 |  16.2 |  2.0 |
| Green figures on a card                                    |   2.2 |  8.4 |
| Red figures on a card                                      |   3.6 |  5.0 |
| White in a green pill                                      |   2.2 |  2.0 |
| White in a red pill                                        |   3.6 |  3.4 |

- **Green is too light.** It is the system's own green, and with white it is under every limit. The figures are bold and have a sign, which helps but does not solve it. iOS has a darker green for whoever turns on Increase Contrast, and the app uses the system's colour, so it follows.
- **The briefing card in dark mode is the worst case.** The accent colour turns light there, and the text on the card stays white. A card that kept the navy would solve it.
- A row that has been read in Radar is shown at half strength.

## Motion

With Reduce Motion turned on:

- the opening shows the finished frame and fades
- the scenes in the welcome pages stand still
- the radar that sweeps when no company is followed stops, with all its logos lit

The ordinary springs, such as a chip that slides or a card that unfolds, are not switched off by the app.

## Sound and film

No sound starts before something has been opened to play. Presentations with a transcript can be read instead of heard: by speaker, with a search, and a tap on a sentence starts the film there. The player has no captions. The briefing can be read aloud by Siri: "Read my briefing in Investor news".

## Touch

Most targets are Apple's own buttons and rows. Two are smaller than the 44 points Apple recommends: the ruler on a chart at 34, and a chip at about 38 in height.
