import Testing
@testable import InvestorNews

struct NumberCheckTests {
    @Test("A number inside a longer number is not the same number", arguments: [
        ("Revenue grew 5 %", "Revenue grew 15 %"),
        ("The margin is 1.6 %", "The margin is 11.6 %"),
        ("It sold 200 units", "It sold 1,200 units"),
        ("Growth of 18 %", "Growth of 18.5 %"),
        ("Revenue of DKK 52 million", "Revenue of DKK 528 million"),
        ("It happened in 2026", "It happened in 202"),
    ])
    func rejectsParts(text: String, source: String) {
        #expect(!BriefingVerifier.isConsistent(text, with: [source]))
    }

    @Test("The same number passes in Danish and in English writing", arguments: [
        ("Omsætningen steg 7,4 %", "Revenue rose 7.4%"),
        ("5.260 mio. kr.", "DKK 5,260 million"),
        ("Between 2,020 and 2,080", "2.020 til 2.080 mio. kr."),
        ("Up 18 %.", "18"),
        ("Q3 was strong", "Interim report Q3 2026"),
    ])
    func acceptsBothLanguages(text: String, source: String) {
        #expect(BriefingVerifier.isConsistent(text, with: [source]))
    }

    @Test func everyNumberHasToBeInTheSource() {
        let facts = ["Revenue: DKK 528 million", "Growth: 18 %"]
        #expect(BriefingVerifier.isConsistent("Revenue grew 18 % to DKK 528 million", with: facts))
        #expect(!BriefingVerifier.isConsistent("Revenue grew 18 % to DKK 528 million in 3 months", with: facts))
    }

    @Test func wordsWithoutNumbersPass() {
        #expect(BriefingVerifier.isConsistent("The outlook is unchanged", with: []))
        #expect(!BriefingVerifier.isConsistent("The outlook is 1 % higher", with: []))
    }

    @Test func aListOfNumbersIsReadOneByOne() {
        #expect(BriefingVerifier.numbers(in: "4, 5 and 6.") == ["4", "5", "6"])
        #expect(BriefingVerifier.numbers(in: "15.5 to 16.5 %") == ["15,5", "16,5"])
    }
}
