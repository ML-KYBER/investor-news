# Every screen has an address

7 November 2026

**Decision.** In a debug build a launch argument leads straight to a screen: `-tab radar`, `-open company/Novo-Nordisk`, `-open valuation`, `-settings`. The list is in [ContentView](../../Investor%20news/App/ContentView.swift).

**Why.** Some screens are six taps deep, and some need a company with a certain kind of news. To look at one after each change, in two languages and in dark mode, it has to be one line in a terminal. Later [the pictures](../media.md) in these pages were made the same way, and anybody can take them again.

**What it costs.** A new screen needs a line in that list. All of it is inside `#if DEBUG`, so a release build has none of it.
