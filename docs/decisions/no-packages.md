# No third-party packages

29 September 2026

**Decision.** The app uses what comes with iOS and nothing else: SwiftUI, Swift Charts, AVKit, PDFKit, WidgetKit, ActivityKit, Foundation Models and a few more. No package, no analytics, no crash service, no bundled font.

**Why.** Every package is code that runs with the reader's holdings and that somebody has to follow. The system already draws charts, plays films, reads PDFs and holds a language model. What was missing was small: a feed reader of a hundred lines, a market map, moving averages.

**What it costs.**

- The minimum is iOS 26, because the app leans on what came with it.
- What a chart library has for nothing, such as relative strength, is written and [tested](../testing.md) here. The tests found two mistakes in it.
- We hear of a crash when somebody tells us.
