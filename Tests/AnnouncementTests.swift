import Foundation
import Testing
@testable import InvestorNews

struct AnnouncementTests {
    private func kind(_ title: String, category: String? = nil, direction: String? = nil) -> AnnouncementKind? {
        AnnouncementKind(category: category, direction: direction, title: title)
    }

    @Test("The title decides when the exchange gives no category", arguments: [
        ("Selskabet opjusterer forventningerne til 2026", AnnouncementKind.raised),
        ("Company raises its guidance for the full year", .raised),
        ("Nedjustering af forventningerne til 2026", .lowered),
        ("Profit warning", .lowered),
        ("Interim report for the third quarter of 2026", .results),
        ("Årsrapport 2025", .results),
        ("Transactions in connection with share buyback programme", .buyback),
        ("Indberetning om ledende medarbejderes handler med aktier", .managers),
        ("Major shareholder announcement", .shareholder),
        ("Indkaldelse til ordinær generalforsamling", .meeting),
    ])
    func fromTitle(title: String, expected: AnnouncementKind) {
        #expect(kind(title) == expected)
    }

    @Test("Words of raising and lowering need an outlook beside them", arguments: [
        "Company raises DKK 50 million in new capital", "Bank lowers its lending rate", "Change in the executive board", "Finanskalender for 2027",
    ])
    func noKind(title: String) {
        #expect(kind(title) == nil)
    }

    @Test func theCategoryWinsOverTheTitle() {
        #expect(kind("Company raises its guidance", category: "RESULTS") == .results)
        #expect(kind("Annual report", category: "CHANGES_OF_GUIDANCE", direction: "NEGATIVE") == .lowered)
        #expect(kind("Annual report", category: "CHANGES_OF_GUIDANCE", direction: "POSITIVE") == .raised)
        #expect(kind("Company raises its guidance", category: "CHANGES_OF_GUIDANCE") == .guidance)
        #expect(kind("Company raises its guidance", category: "OTHER") == .raised)
    }

    @Test func anUpgradeInsideAReportIsTheBiggerNews() {
        #expect(kind("Interim report Q3 2026: guidance raised") == .raised)
        #expect(kind("Delårsrapport Q3 2026 og nedjustering") == .lowered)
    }

    @Test func routineNoticesAreNotTelling() {
        let date = day(2026, 11, 12, 8)
        #expect(announcement("Aktietilbagekøb i uge 45", at: date).isRoutine)
        #expect(announcement("Invitation to webcast on the interim report", at: date).isRoutine)
        #expect(!announcement("Interim report Q3 2026", at: date).isRoutine)
        #expect(announcement("Interim report Q3 2026", at: date).isTelling)
        #expect(!announcement("Aktietilbagekøb i uge 45", at: date).isTelling)
    }

    @Test func aTranslationDoesNotShowTwice() {
        let morning = day(2026, 11, 12, 8)
        let noon = day(2026, 11, 12, 12)
        let items = [
            announcement("Interim report", at: morning, lang: "en", id: "a"), announcement("Delårsrapport", at: morning, lang: "da", id: "b"),
            announcement("Only in English", at: noon, lang: "en", id: "c"), announcement("Only in English", at: noon, lang: "en", id: "c"),
        ]
        #expect(items.preferring("da").map(\.id) == ["b", "c"])
        #expect(items.preferring("en").map(\.id) == ["a", "c"])
    }
}
