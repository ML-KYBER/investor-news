import Foundation
import Testing
@testable import InvestorNews

struct DemoNewsTests {
    private let now = day(2026, 11, 12, 18)

    init() {
        Demo.register()
    }

    private var facts: SampleFacts {
        var facts = SampleFacts()
        facts.session = day(2026, 11, 12)
        facts.index = -0.84
        facts.moves = [
            SampleFacts.Move(slug: "Vestas-Wind-Systems", name: "Vestas Wind Systems", change: 4.26, price: 131.4, currency: "DKK", turnover: 400_000_000, sector: "Energy"),
            SampleFacts.Move(slug: "Coloplast", name: "Coloplast", change: -3.17, price: 612, currency: "DKK", turnover: 200_000_000, sector: "Health Care"),
            SampleFacts.Move(slug: "Tryg", name: "Tryg", change: 0.4, price: 160, currency: "DKK", turnover: 100_000_000, sector: "Financials"),
            SampleFacts.Move(slug: "Dantax", name: "Dantax", change: 9, price: 300, currency: "DKK", turnover: 40_000, sector: nil),
        ]
        facts.notices = [
            SampleFacts.Notice(id: "n1", slug: "DSV", name: "DSV", title: "61/2026 - Interim report Q3 2026", date: day(2026, 11, 12, 8), kind: .results, sector: "Industrials"),
            SampleFacts.Notice(id: "n2", slug: "ISS", name: "ISS", title: "Transactions in share buyback programme", date: day(2026, 11, 12, 9), kind: .buyback, sector: "Industrials"),
        ]
        facts.quotes = [SampleFacts.Quote(id: "BTC", value: 90_000, change: -2.04, date: now), SampleFacts.Quote(id: "EURUSD", value: 1.0834, change: nil, date: day(2026, 11, 12))]
        return facts
    }

    private var sources: [String] {
        facts.moves.map { "\($0.name) \(String(format: "%.1f", abs($0.change))) \($0.price) \(Int($0.price))" } + facts.notices.map { $0.name + " " + $0.title } + ["C25 0.8", "2.0 24", "1.0834"]
    }

    @Test("A headline about a real company holds only fetched numbers", arguments: [true, false])
    func onlyFacts(isDanish: Bool) {
        let headlines = SampleNews.headlines(facts: facts, isDanish: isDanish, now: now)
        let real = headlines.filter { !$0.url.path.hasPrefix("/story/") }
        #expect(real.count > 10)
        for headline in real {
            #expect(BriefingVerifier.isConsistent(headline.title, with: sources), "\(headline.title)")
        }
    }

    @Test("The direction of a move is told as it was", arguments: [true, false])
    func direction(isDanish: Bool) {
        let up = Set(isDanish ? ["stiger", "steget", "oppe", "op"] : ["rises", "up", "gains"])
        let down = Set(isDanish ? ["falder", "faldet", "nede", "ned"] : ["falls", "down", "loses"])
        for move in facts.moves {
            for title in SampleNews.moveTitles(move, isDanish: isDanish) {
                let words = Set(title.split(separator: " ").map(String.init))
                #expect(words.isDisjoint(with: move.change > 0 ? down : up), "\(title)")
                #expect(!words.isDisjoint(with: move.change > 0 ? up : down), "\(title)")
                #expect(title.contains(move.name))
            }
        }
    }

    @Test("An index that has hardly moved neither rises nor falls", arguments: [true, false])
    func flatIndex(isDanish: Bool) {
        for change in [0, 0.04, -0.04] {
            for title in SampleNews.indexTitles(change, isDanish: isDanish) {
                #expect(!title.replacing("C25", with: "").contains(where: \.isNumber) && title.contains("C25"), "\(title)")
            }
        }
        #expect(SampleNews.indexTitles(-0.06, isDanish: isDanish).allSatisfy { $0.replacing("C25", with: "").contains(where: \.isNumber) })
    }

    @Test func aMoveIsNeverReportedBeforeTheMarketOpens() {
        let moves = SampleNews.headlines(facts: facts, isDanish: false, now: day(2026, 11, 12, 9, 25)).filter { $0.url.path.hasPrefix("/move/") || $0.url.path.hasPrefix("/index/") }
        #expect(!moves.isEmpty)
        #expect(moves.allSatisfy { $0.date > day(2026, 11, 12, 9) })
    }

    @Test func smallAndThinlyTradedMovesAreNotNews() {
        let paths = SampleNews.headlines(facts: facts, isDanish: true, now: now).map(\.url.path)
        #expect(paths.contains { $0.contains("Vestas") })
        #expect(!paths.contains { $0.contains("Tryg") || $0.contains("Dantax") })
    }

    @Test("An announcement keeps its own title and always names its company", arguments: [
        ("61/2026 - Interim report Q3 2026.", "Interim report Q3 2026"), ("[Notice] Interim report", "Interim report"), ("Tindvik Energi A/S: Interim report", "Interim report"), ("Financial   calendar\n2027", "Financial calendar 2027"),
    ])
    func noticeTitle(title: String, cleaned: String) {
        for kind in [SampleFacts.Notice.Kind.results, .outlook, .buyback, .managers, .other] {
            let notice = SampleFacts.Notice(id: "n", slug: "tindvik", name: "Tindvik Energi", title: title, date: now, kind: kind, sector: nil)
            for isDanish in [true, false] {
                let titles = SampleNews.noticeTitles(notice, isDanish: isDanish)
                #expect(titles.allSatisfy { $0.contains("Tindvik Energi") })
                #expect(titles.allSatisfy { BriefingVerifier.isConsistent($0, with: [title]) })
                if kind == .results || kind == .other {
                    #expect(titles.first == "Tindvik Energi: " + cleaned)
                }
            }
        }
    }

    @Test func everythingIsMarkedAsASampleAndNothingIsInTheFuture() {
        let headlines = SampleNews.headlines(facts: facts, isDanish: false, now: now)
        #expect(headlines.allSatisfy { $0.isSample && $0.date <= now })
        #expect(Set(headlines.map(\.url)).count == headlines.count)
        #expect(Set(headlines.map(\.source)) == Set(SampleNews.outlets.map(\.name)))
        #expect(SampleNews.outlets.allSatisfy { $0.isSample })
    }

    @Test("Invented news never points at a listed company", arguments: SampleStory.companies + SampleStory.themes)
    func stories(story: SampleStory) {
        for title in story.titles {
            for text in [title.en, title.da] {
                #expect(StockNews.analyze(title: text, topic: story.topic).companies.isEmpty, "\(text)")
            }
        }
        #expect((story.titles + story.body).allSatisfy { !$0.en.isEmpty && !$0.da.isEmpty && $0.en != $0.da })
        for text in story.titles + story.body {
            #expect(BriefingVerifier.isConsistent(text.da, with: [text.en]) && BriefingVerifier.isConsistent(text.en, with: [text.da]), "\(text.en)")
        }
    }

    @Test func theRealCodeBringsTheSamplesToLife() async throws {
        let headlines = await MarketNews.sample(country: .denmark, facts: facts, isDanish: true)
        let vestas = headlines.filter { $0.url.path.hasPrefix("/move/Vestas") }
        #expect(vestas.count > 2)
        #expect(Set(vestas.compactMap(\.story)).count == 1)
        #expect(vestas.allSatisfy { $0.companies == ["Vestas-Wind-Systems"] && $0.isStock })
        #expect(vestas.first?.outlets.count == vestas.count)
        #expect(MediaBarometer.buzz(headlines, now: now).first?.slug == "Vestas-Wind-Systems")
    }
}

struct DemoDataTests {
    init() {
        Demo.register()
    }

    @Test func thePeopleAreInventedAndTheNumbersStayTheSame() {
        let started = day(2026, 11, 12, 10)
        let report = SampleRegistrations.report(eventID: "sample-1", liveTime: started)
        let again = SampleRegistrations.report(eventID: "sample-1", liveTime: started)
        #expect(report.registrants.count >= 150)
        #expect(report.registrants.map(\.answers) == again.registrants.map(\.answers))
        #expect(report.registrants.map(\.answers) != SampleRegistrations.report(eventID: "sample-2", liveTime: started).registrants.map(\.answers))
        #expect(report.registrants.allSatisfy { $0.answers["Email"]?.hasSuffix("@example.com") == true })
        #expect(Set(report.registrants.compactMap { $0.answers["Email"] }).count == report.registrants.count)
        #expect(Set(report.companies.map(\.name)).isSubset(of: ["Private investor", "Asset manager", "Pension fund", "Family office", "Bank", "Press", "Student"]))
        #expect(SampleInderes.email.hasSuffix("@example.com"))
    }

    @Test func nobodyHasWatchedAnEventThatHasNotBegun() {
        let report = SampleRegistrations.report(eventID: "sample-3", liveTime: .now.addingTimeInterval(3 * 86_400))
        #expect(report.attended == 0)
        #expect(report.averageMinutes == nil)
        #expect(report.audience.isEmpty)
        #expect(report.registrants.allSatisfy { ($0.registeredAt ?? .distantFuture) <= .now })
    }

    @Test func theAudienceIsNeverLargerThanTheGuestList() {
        let report = SampleRegistrations.report(eventID: "sample-4", liveTime: day(2026, 11, 12, 10))
        #expect(report.audience.allSatisfy { $0.viewers <= report.watchedLive })
        #expect(report.attended <= report.watchedLive + report.watchedRecording)
        #expect(report.registrants.compactMap(\.watched).allSatisfy { $0.lowerBound >= 0 && $0.upperBound <= report.minutes })
        #expect(report.perDay.map(\.count).reduce(0, +) == report.registrants.count)
    }

    @Test func aRealEventIsNeverNamedOnTheStatistics() {
        let real = Presentation(id: "42", title: "A real event", imgUrl: nil, liveTime: .now, isLive: false, videoEmbedUrl: nil, htmlBody: nil, publishers: nil, companies: [Company(name: "Real", slug: "real", squareLogoUrl: nil)], pageUrl: "/event")
        let shown = SampleRegistrations.presentation(for: real, locale: english)
        #expect(shown.isSample)
        #expect(shown.title == "Sample presentation")
        #expect(shown.companies == nil && shown.pageUrl == nil)
    }

    @Test func theQuartersOfTheSampleCompanyAddUpToItsYear() throws {
        let statements = try #require(SampleCompany.statements(SampleCompany.slug))
        let year = try #require(statements.years.first { $0.figures.year == 2025 }).figures
        let quarters = statements.quarters.map(\.figures).filter { $0.year == 2025 }
        #expect(quarters.count == 4)
        for path in [\FinancialYear.revenue, \.ebitda, \.ebitReported, \.netIncome] {
            #expect(isClose(quarters.compactMap { $0[keyPath: path] }.reduce(0, +), try #require(year[keyPath: path]), within: 1))
        }
        #expect(SampleCompany.statements("Vestas-Wind-Systems") == nil)
    }

    @Test func theCallSaysWhatTheFiguresSay() throws {
        let quarters = try #require(SampleCompany.statements(SampleCompany.slug)).quarters
        let latest = try #require(quarters.last)
        let revenue = try #require(latest.figures.revenue) / 1_000_000
        let nineMonths = quarters.suffix(3).compactMap(\.figures.revenue).reduce(0, +) / 1_000_000
        let text = SampleTranscript.transcript.text
        #expect(text.contains("Revenue rose \(Int(try #require(latest.revenueGrowth).rounded()))% to DKK \(Int(revenue)) million"))
        #expect(text.contains("For the first nine months revenue was DKK \(Int(nineMonths).formatted(.number.locale(english))) million"))
        #expect(text.contains("widened by 2.2 points to \((try #require(latest.ebitdaMargin) * 100).formatted(.number.precision(.fractionLength(1)).locale(english)))%"))
        #expect(SampleTranscript.starts.count == SampleTranscript.chapters.count)
        #expect(SampleTranscript.starts == SampleTranscript.starts.sorted())
    }

    @Test func theUpcomingEventIsOnAMondayMorningAndAtLeastADayAway() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
        let start = SampleEvents.upcoming.liveTime
        #expect(start.timeIntervalSinceNow >= 86_400)
        #expect(calendar.component(.weekday, from: start) == 2)
        #expect(calendar.component(.hour, from: start) == 10)
        #expect(SampleEvents.all.allSatisfy { $0.isSample })
    }

    @Test func theIndexListHasTwentyFiveShares() {
        #expect(IndexMembers.c25.count == 25)
    }
}
