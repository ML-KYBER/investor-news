import Foundation
import Testing
@testable import InvestorNews

struct StoryTests {
    private let now = day(2026, 11, 12, 12)

    private func at(_ hours: Double) -> Date {
        now.addingTimeInterval(-hours * 3600)
    }

    private var filler: [Headline] {
        [
            "Havnen i Esbjerg får en ny kaj", "Frost på vej over Jylland", "Museum åbner udstilling om radioer", "Togene kører igen efter stormen",
            "Regeringen spiller ud med finanslov", "Kaffen bliver dyrere i supermarkedet",
        ].map { headline($0, "Erhvervskompasset", at: at(2)) }
    }

    private func story(_ title: String, in headlines: [Headline]) -> Int? {
        headlines.first { $0.title == title }?.story
    }

    @Test func twoOutletsOnTheSameNewsBecomeOneStory() {
        let a = "Tindvik Energi vinder serviceaftale på 48 havvindmøller"
        let b = "Serviceaftale på 48 havvindmøller går til Tindvik"
        let grouped = Stories.group([headline(a, "Børsloggen", at: at(1)), headline(b, "Morgenkursen", at: at(2))] + filler, now: now)
        #expect(story(a, in: grouped) == story(b, in: grouped))
        #expect(Set(grouped.first { $0.title == a }?.outlets ?? []) == ["Børsloggen", "Morgenkursen"])
        #expect(Set(grouped.compactMap(\.story)).count == filler.count + 1)
    }

    @Test func twoStoriesOnTheSameCompanyStayApart() {
        let a = "Tindvik Energi vinder serviceaftale på 48 havvindmøller"
        let b = "Tindvik Energi søger 60 ingeniører til ny testhal"
        let grouped = Stories.group([headline(a, "Børsloggen", at: at(1)), headline(b, "Morgenkursen", at: at(2))] + filler, now: now)
        #expect(story(a, in: grouped) != story(b, in: grouped))
    }

    @Test func anOutletIsInAStoryOnlyOnce() {
        let first = "Tindvik Energi vinder serviceaftale på 48 havvindmøller"
        let update = "Opdateret: Tindvik Energi vinder serviceaftale på 48 havvindmøller"
        let grouped = Stories.group([headline(first, "Børsloggen", at: at(1)), headline(update, "Børsloggen", at: at(2))] + filler, now: now)
        #expect(story(first, in: grouped) != story(update, in: grouped))
    }

    @Test func theSameHeadlineDaysLaterIsANewStory() {
        let title = "Tindvik Energi vinder serviceaftale på 48 havvindmøller"
        func isOneStory(_ gap: Double) -> Bool {
            let grouped = Stories.group([headline(title, "Børsloggen", at: at(1)), headline(title, "Morgenkursen", at: at(1 + gap))] + filler, now: now)
            return Set(grouped.filter { $0.title == title }.compactMap(\.story)).count == 1
        }
        #expect(isOneStory(35))
        #expect(!isOneStory(37))
    }

    @Test func sharedEverydayWordsDoNotMakeAStory() {
        let a = "Priserne stiger igen i hele landet"
        let b = "Temperaturen stiger igen i hele landet"
        let grouped = Stories.group([headline(a, "Børsloggen", at: at(1)), headline(b, "Morgenkursen", at: at(1))] + filler, now: now)
        #expect(story(a, in: grouped) != story(b, in: grouped))
    }

    @Test func theOutletWithAPictureLeadsAndTheScoreIsShared() {
        let title = "Tindvik Energi vinder serviceaftale på 48 havvindmøller"
        let grouped = Stories.group([
            headline(title, "Børsloggen", at: at(3)),
            headline(title, "Morgenkursen", at: at(2), image: true),
            headline(title, "Finanstinden", at: at(1), frontPage: 0),
        ] + filler, now: now).filter { $0.title == title }
        #expect(grouped.first?.outlets == ["Morgenkursen", "Finanstinden", "Børsloggen"])
        #expect(Set(grouped.map(\.score)).count == 1)
    }

    @Test func moreOutletsAndTheFrontPageLiftAStory() {
        let shared = "Tindvik Energi vinder serviceaftale på 48 havvindmøller"
        let front = "Sølvkær Lines bestiller to containerskibe"
        let grouped = Stories.group([
            headline(shared, "Børsloggen", at: at(1)), headline(shared, "Morgenkursen", at: at(1)),
            headline(front, "Børsloggen", at: at(1), frontPage: 0),
        ] + filler, now: now)
        func score(_ title: String) -> Double {
            grouped.first { $0.title == title }?.score ?? 0
        }
        #expect(score(shared) > score("Frost på vej over Jylland"))
        #expect(score(front) > score(shared))
        let old = Stories.group([headline(shared, at: at(25))], now: now)
        #expect(old.first?.score == 0)
    }
}
