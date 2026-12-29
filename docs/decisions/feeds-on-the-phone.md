# Feeds are read on the phone

6 November 2026

**Decision.** The app fetches each outlet's own feed, as any feed reader does. It keeps the headline, the link, the time, the picture's address and whether there is a paywall. A tap opens the article at the outlet.

**Why.** It gives the reader many outlets in one place and leaves the reading, the advertising and the subscription where they belong. No collection of headlines exists anywhere else than on the reader's phone.

What an outlet's terms say decides whether it is in the list at all. The table is in [data.md](../data.md#the-outlets).

**What it costs.**

- Feeds are as they are: five ways to write a date, broken XML, pictures that are missing. [NewsFeedReader](../../Investor%20news/News/NewsFeedReader.swift) puts up with a good deal.
- History begins when the app is installed. Headlines are kept for seven days, and mentions of followed companies for up to 400.
- Good outlets are missing, because they have no feed or do not allow this.
