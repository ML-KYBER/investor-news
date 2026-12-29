# English in the code, Danish beside it

29 September 2026

**Decision.** The English sentence is the key, the Danish one stands in a string catalog, and the language is a choice in the app that takes effect at once.

**Why.** Code that says `Text("Nothing new found")` can be read without looking anything up. A catalog is one file per target, and a missing translation can be found by a machine. The choice in the app lets a phone in one language hold the app in the other.

**What it costs.**

- To change an English text is to change its key, and the Danish one has to be moved along.
- The tab bar, the notifications and the sentences built in code do not pick up the choice by themselves. They are given a locale by hand.
- Widgets and Siri still follow the phone. See [localisation.md](../localisation.md).
