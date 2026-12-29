# Glossary

Words used in the app, the code and these pages.

## The app's own words

- **Alert:** a notification about something new in a company you follow. Made on the phone, not sent from a server.
- **Barometer:** the media barometer, which sets the number of articles about a company beside its share price.
- **Briefing:** Radar's short account of the day. It comes in five variants: before the opening, morning, midday, evening and weekend.
- **Client:** a listed company that HC Andersen Capital works for and covers. Clients have a badge.
- **Coverage:** all the outlets that have written about the same story.
- **Curtain:** the app's mark, shown over the first moment of a start.
- **Demo data:** the invented outlets, people, channels and company that the app starts with. Always marked.
- **Digest:** a few short points on what one text says, written by the model on the phone.
- **Exchange:** in a transcript, one question and its answer.
- **Fact:** one thing that Radar knows, with a kind, a source, a time and a weight. Everything in a briefing is a fact.
- **Hidden part:** something the original app has and this version only describes. See [hidden.md](hidden.md).
- **Inbox:** the list "Since last time", with what is new since your last visit.
- **Ledger:** everything Radar has noted, also what was not picked for a briefing.
- **Number check:** the rule that every number the model writes must be in the text it was given.
- **Period:** Radar's look back over a week, a month or a year.
- **Profile:** investor or analyst. The same facts in a different order and depth.
- **Ring:** how close a fact is to you: your own companies, clients, or the market.
- **Routine announcement:** one that has to be sent but seldom moves a share, such as the weekly report on a buyback. The opposite is a telling one.
- **Scorecard:** the figures from a new report, shown for four days. Before the report there is a preview.
- **Slug:** the short name of a company in a web address. The code uses it as the company's id.
- **Story:** headlines from different outlets about the same event, shown as one.
- **Theme:** a subject that headlines are gathered under, found by lists of words.
- **Tour:** a test that walks through the app and takes the pictures.
- **Universe:** all the facts Radar has at the moment.
- **Weight:** the number that decides which facts come first.

## Names

- **Apple Intelligence:** Apple's name for the language model and other features built into newer iPhones.
- **C25:** the index of the 25 leading shares in Copenhagen.
- **First North:** Nasdaq's market for smaller companies, with lighter rules than the main market.
- **HC Andersen Capital, HCA:** a Danish firm that makes research on listed companies and presentations with them.
- **Inderes:** a Nordic service for investors. Nearly everything about companies in the app comes from there.
- **Morgenbørs:** HC Andersen Capital's morning show on weekdays.
- **OMXC:** the family of indexes for the Copenhagen exchange. OMXC PI covers all shares.
- **Tindvik Energi:** the invented company in the demo data.
- **Videosync:** the platform that shows the presentations with film and slides.

## Shares and markets

- **Beta:** how much a share tends to move when the market moves 1 %.
- **Breadth:** how many shares go up against how many go down.
- **Buyback:** a company buying its own shares.
- **Correlation:** how closely two curves follow each other, from -1 to 1.
- **Drawdown:** the fall from a high to the low after it.
- **Ex-dividend day:** the first day the share trades without the right to the coming dividend. The price usually falls by about as much.
- **Guidance:** what the company itself expects of the year.
- **Insider trade:** here a legal and reported trade by a manager or a board member in their own company.
- **Last close:** the price when the exchange last closed.
- **MACD:** the distance between a fast and a slow average of the price, used to see a change of direction.
- **RSI:** a number from 0 to 100 for how much of the recent movement has been up.
- **Segment:** large, mid or small, by market value.
- **Short position:** a bet that a share will fall. Those of 0.5 % of the shares and up are made public by the Danish FSA.
- **SMA:** simple moving average, the mean price over the last 20, 50 or 200 days.
- **Turnover:** the value of the shares traded in a day.
- **Volatility:** how much a price swings, worked out per year.

## Figures and valuation

- **DCF:** discounted cash flow, a way to value a company by what it is expected to earn, counted back to today.
- **Dividend yield:** the yearly dividend as a share of the price.
- **EBIT:** earnings before interest and tax. The EBIT margin is EBIT as a share of revenue.
- **EPS:** earnings per share.
- **EV/EBIT:** the value of the whole company, debt included, against its EBIT.
- **Implied growth:** the growth that today's price asks for, found by turning the calculation around.
- **P/E:** the price against the earnings per share.
- **P/S:** the market value against the revenue.
- **Reinvestment:** the part of the profit that is put back into the company to make it grow.
- **Sensitivity:** how much a value changes when the assumptions change a little.
- **Terminal growth:** the growth assumed for all the years after the fifth.
- **TTM:** trailing twelve months, the last four quarters added together.
- **WACC:** weighted average cost of capital, the return that owners and lenders ask for.

## Technical words

- **Actor:** a part of a program that does one thing at a time, so that two tasks cannot change the same thing at once. The main actor is the one that draws the screen.
- **App group:** a place on the phone that an app and its widgets can both read.
- **Dynamic Island:** the black field at the top of newer iPhones, where a Live Activity can be shown.
- **Extension:** a small program inside the app that iOS runs on its own, here for the widgets.
- **Feed:** a file where an outlet lists its newest headlines. In the code also the type for long lists.
- **GraphQL:** a way to ask a server for exactly the fields you need, used by Inderes.
- **Live Activity:** something in progress, shown on the Lock Screen and in the Dynamic Island.
- **Stale date:** the time after which a Live Activity is to be shown as out of date.
- **Store:** the object that holds everything about one subject and that the views read from.
- **Timeline:** the row of pictures a widget gives iOS in advance, each with its time.
