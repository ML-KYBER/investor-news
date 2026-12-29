# The main actor by default

29 September 2026, the news loading 6 November 2026

**Decision.** All code in the app runs on the main actor unless it says otherwise. What is heavy is marked `nonisolated`, and what has to leave the caller is marked `@concurrent`.

**Why.** Most of an app is screens and the state behind them, and that belongs on the main actor anyway. With this as the rule there are few places where two threads can meet, and they can be found by searching for a word.

The trap is that a `nonisolated` async function stays with whoever called it, so that word alone does not free the screen. `@concurrent` on [MarketNews](../../Investor%20news/News/MarketNews.swift) was what moved the downloads, the parsing and the grouping away.

**What it costs.**

- Work is on the main thread until somebody notices, so a new piece of heavy code has to be thought about.
- What is shared between threads needs a lock. There are two: the parsed feeds and the log of the tools behind Ask Radar.
- The project still builds in Swift 5 mode, where the compiler warns about more than it forbids.
