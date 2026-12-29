# Performance

The heavy work in the app is reading: a whole country's feeds at a time, headlines compared with each other, companies looked for by name, facts sorted for a briefing. All of it happens on the phone, so it has to be done without anybody noticing.

## The habits

- **Nothing heavy on the main thread.** The news types are free of the main actor, and downloads, parsing, grouping and the spotting of companies run beside it. Why that takes a word in the code is in [main-actor-by-default](decisions/main-actor-by-default.md).
- **What was there last time comes first.** The cached headlines are shown at once, and the fresh ones replace them.
- **Unchanged is not read again.** Each feed gets a fingerprint. If the bytes are the same as last time, the parsed headlines are used again.
- **One question for many.** The followed companies are fetched in one request, with their announcements, insider trades, short positions and prices. Whether a presentation has a transcript comes with the list.
- **One run at a time.** Two screens that need the same thing wait for the same load.
- **Fewer points than days.** A company's chart draws at most about 600 points, also over ten years.
- **Lists are lazy, and what is off the screen rests.** A tab that is not open does not refresh. How often each thing is fetched is in [data.md](data.md#how-often).
- **A summary is made once.** It is kept on the phone and read from there. The model is the slowest part of the app by far.

## Measured

On a Mac with an M4 Pro, 29 December 2026, with the app's own files built for release through the [test package](testing.md) and the real Danish feeds. Network times are from a single load. The rest is the middle of 15 runs.

| What                                                        |     Time |
| ----------------------------------------------------------- | -------: |
| Fetch, parse, group and sort all the Danish feeds           |   0.81 s |
| The same again right after                                  |   0.52 s |
| Read the cached headlines and group them, before the network |   23 ms |
| Group 907 headlines into 806 stories                        |    13 ms |
| Look for companies in 907 headlines                         |     5 ms |
| Three averages, relative strength and momentum for 300 points | 0.006 ms |

An iPhone is slower than this, and its network decides the first two rows.

Two older figures, from 6 November 2026:

- The first way of finding companies in headlines used regular expressions and took 80 ms for 1,500 headlines, on the main thread. Comparing words took it to 11.
- On an iPhone 17 a briefing for the analyst profile took 49 seconds, with 118 facts and one summary by the on-device model. Nobody has to wait for that: the briefing is shown when the data is there, and the summaries come in afterwards.

## What it costs

- The opening animation takes a little over a second and waits up to about three for the first headlines. On a slow line that is time spent looking at a logo.
- Pictures are loaded in the size the source has them. They are not made smaller, and there is no cache for them beyond the system's.
- The HCA tab builds both its pages at once, so that switching between them does not load anything again. That is memory for a page one may not open.
- Nothing here was measured with Instruments, and there are no figures for battery or memory.
