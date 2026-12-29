# Company pages

One page per listed company, with everything the app knows about it. A name leads there from anywhere in the app.

| The page | Why it moves | Results days |
| --- | --- | --- |
| <img src="../images/company/page.webp" width="240" alt="A company page with price and chart"> | <img src="../images/company/why-it-moves.webp" width="240" alt="The card that explains today's move"> | <img src="../images/company/results-days.webp" width="240" alt="How the share moved on its report days"> |

The most current things come first: a live presentation, the price, your holding, why the share moves today, and results if they are near. Then follow announcements, returns, key figures, dates, media, presentations and research, and at last what the company does and who owns it. A part without content is left out.

Companies that HC Andersen Capital covers carry a badge and have their presentations and research on the page.

| A company HCA covers | Its presentations and research |
| --- | --- |
| <img src="../images/company/client.webp" width="240" alt="A company page with the badge of an HCA client"> | <img src="../images/company/client-content.webp" width="240" alt="Presentations and research on a company page"> |

## Why is the stock moving?

The card looks for a reason in a fixed order and stops at the first one that fits:

1. An announcement from the company itself, guidance and results before anything else.
2. The day the share trades without its dividend, if it falls.
3. A results day.
4. What the media have written in the last 24 hours.
5. News from the day before that is still at work.
6. The sector, if at least two others move the same way by 1 % or more on average, and this share moves no more than two and a half times as much.

If the move is 3 % or more and none of them fits, the card says "Nothing new found". That is an answer too. It never guesses.

News that came after the last close counts for today, because that is when the market could react. The rule is plain code in [MoveExplanation](../../Investor%20news/Radar/MoveExplanation.swift) and has [tests](../../Tests/MoveExplanationTests.swift). What the card shows is what came at the same time as the move. It is not proof of a cause.

## The chart

<img src="../images/company/chart-tools.webp" width="240" align="right" alt="The chart with averages and other tools">

From one month to everything there is. Hold and drag across it to measure the change between two days.

The tools can be switched on one by one: averages over 20, 50 and 200 days, the high and the low, a logarithmic scale, RSI and MACD. Below are the return, the swings and the worst fall in the period. The [glossary](../glossary.md) explains the words.

**Returns** show the share over several periods, and a small calculator answers "what if I had invested then?". **Results days** show how the share moved the last eight times the company reported. A report that came after the exchange closed counts for the next trading day.

<br clear="all">

| Returns | If you had invested | Against the market |
| --- | --- | --- |
| <img src="../images/company/returns.webp" width="240" alt="Returns and key figures"> | <img src="../images/company/return-calculator.webp" width="240" alt="A calculator for an earlier investment"> | <img src="../images/company/against-the-market.webp" width="240" alt="The share against the C25"> |

## Tools

<img src="../images/company/tools.webp" width="240" align="right" alt="The list of tools for one company">

The button at the top opens the tools for the company: statements, valuation, your own estimates, transcripts, managers' trades, shareholders, short positions, dividends, the calendar, comparisons and the calculator.

The ones below are shown with Tindvik Energi, a company that does not exist, so that no real company is given a value here. Every figure in those pictures is made up. The tools themselves work on any company with enough figures.

<br clear="all">

### Statements

| The company | By year | By quarter |
| --- | --- | --- |
| <img src="../images/company/sample.webp" width="240" alt="The page of the invented company"> | <img src="../images/company/statements.webp" width="240" alt="Financial statements by year"> | <img src="../images/company/statements-quarters.webp" width="240" alt="Financial statements by quarter"> |

Income, margins, balance and multiples by year or by quarter, with the last four quarters added together as a year of their own. A table can be exported.

### Valuation

| The result | The assumptions | Five years ahead |
| --- | --- | --- |
| <img src="../images/company/valuation.webp" width="240" alt="A calculated value beside the price"> | <img src="../images/company/valuation-sensitivity.webp" width="240" alt="How the value changes with the assumptions"> | <img src="../images/company/valuation-projection.webp" width="240" alt="Five years of calculated cash flow"> |

A discounted cash flow over five years, done in [code](../../Investor%20news/Companies/Valuation.swift). It starts from the company's own past: its growth, kept between a fall of 10 % and a rise of 15 % a year, and its margin. The rest are ordinary starting points, such as 8 % in required return and 2 % growth after the fifth year. You can change them and see the value follow.

Two views keep it honest. A table shows how much the value changes when the required return and the growth change a little, which is usually a lot. And the calculation can be turned around: how fast must the company grow for today's price to be right?

On a phone with Apple Intelligence, three sentences explain the result. Every number in them must be in the calculation, or they are not shown.

It is a calculator and not a recommendation.

### Your own estimates

<img src="../images/company/estimates.webp" width="240" align="right" alt="Own estimates of revenue and earnings">

Write down what you expect of revenue, EBIT and earnings per share. When the results are out, the app sets your numbers beside them. Your estimates can also be used in the valuation. They stay on the phone.

<br clear="all">

### Price levels

<img src="../images/company/price-alerts.webp" width="240" align="right" alt="An alert on a price">

Pick a price, above or below today's. You are told once when it is crossed, and can set it again. Like all alerts it depends on when iOS lets the app look, as described under [Radar](radar.md#alerts).

<br clear="all">

### Owners and dividends

| Shareholders | Dividends |
| --- | --- |
| <img src="../images/company/shareholders.webp" width="240" alt="The largest shareholders"> | <img src="../images/company/dividends.webp" width="240" alt="Dividends year by year"> |

## Where in the code

- [CompanyView](../../Investor%20news/Companies/CompanyView.swift): the page and its order
- [`Companies`](../../Investor%20news/Companies): the tools
- [ChartTools](../../Investor%20news/Shared/ChartTools.swift): averages, RSI, MACD and measuring
