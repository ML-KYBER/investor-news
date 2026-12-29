# Radar remembers what you have read

10 November 2026

**Decision.** News about the followed companies is an inbox with a state and not a stream. Something is new, unread or read. "Since last time" counts from the end of the last visit, and coming back within half an hour is the same visit. The state is kept for 30 days.

**Why.** A stream has no end, so one never knows whether something was missed. Somebody who follows ten companies wants to hear "nothing new since yesterday" and put the phone away. The page can only say that if it knows what was seen.

On the first run everything older than a day counts as read, so nobody begins with a week of unread rows. All of it is in [RadarInbox](../../Investor%20news/Radar/RadarInbox.swift).

**What it costs.**

- Each of the six kinds of news needs a key that stays the same, or a row turns unread again.
- An insider trade is dated by the day of the trade. If it is reported late, just after the first run, it can count as read from the start.
- The state is on one phone.
