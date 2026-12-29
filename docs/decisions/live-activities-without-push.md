# Live Activities without push

6 November 2026

**Decision.** The app plans its Live Activities ahead by itself. The next four presentations within seven days are handed to iOS with a starting time and appear on the Lock Screen when they begin, whether the app is open or not. Whatever is on air when the app is open starts at once. The switch is off until somebody turns it on.

**Why.** The usual way is a server that sends a push, and [there is no server](no-server.md). iOS 26 can start an activity at a given time, and presentations have one.

Around it are some rules, all in [LiveActivities](../../Investor%20news/HCA/LiveActivities.swift):

- If the start is moved, the activity is planned again. If the event is called off, it is taken away.
- An activity somebody has swiped away does not come back.
- After half an hour without news it stops saying LIVE and shows when it started. One that iOS started by itself does so after an hour.
- Twenty minutes after the start it is ended at the first check that finds the event off air.

**What it costs.** Only a push can end an activity on time. If the app is not opened and iOS gives it no moment in the background, "Started 10:00" can stay for up to eight hours. Morgenbørs is not announced ahead at the source, so its activity can only begin while the app is open.
