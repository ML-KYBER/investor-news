# Facts first

6 November 2026

**Decision.** Code decides what is news, in which order and with which numbers. The model is only given one finished text at a time and asked to say it in fewer words. Headline, points and reasons in the briefing are sentences with gaps that the data fills.

**Why.** The first version gave the model everything and asked for a briefing. It read well and was wrong: an appointment had become a departure, and a company that had grown by 19 % had got a share that rose by 19 %. The number was right in the second case, so no check of numbers would have caught it. The mistake was to let the model connect things.

Now [UniverseBuilder](../../Investor%20news/Radar/UniverseBuilder.swift) makes the facts, and `BriefingPlanner` in [Briefing](../../Investor%20news/Radar/Briefing.swift) picks among them. Every line can be followed back to its source.

**What it costs.**

- The sentences are plain, and the same kind of day gets the same kind of briefing.
- Every new kind of fact has to be written in code, in two languages.
- A quiet day has a short briefing without any summary.

**The exception** is Ask Radar. There the model itself looks among the facts, because nobody can know the question beforehand. It has five tools to look with, and the answer is shown with its sources.
