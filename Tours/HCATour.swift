import XCTest

final class HCATour: Tour {
    func testPresentations() {
        tab("hca", settle: 8)
        shoot("hca/presentations", "The next presentation and what follows")
        scroll(to: "Sample events")
        shoot("hca/sample-events", "Sample events beside the real ones")
    }

    func testResearch() {
        tab("hca", settle: 8)
        tap("Research", settle: 3)
        shoot("hca/research", "The latest research")
        scroll(to: "Latest research")
        shoot("hca/research-list", "Research as a grid")
        scroll(-3)
        tap("Presentations")
    }

    func testUpcoming() {
        page("event/sample-upcoming")
        shoot("hca/event-upcoming", "An event with countdown, calendar and reminder")
    }

    func testSignUp() {
        page("signUp")
        shoot("hca/sign-up", "The sign-up form answers on the phone")
    }

    func testRecording() {
        page("event/sample-recording", settle: 20)
        shoot("hca/event-recording", "A recording with its summary")
        scroll()
        shoot("hca/event-chapters", "Chapters and slides")
    }

    func testPlayer() {
        page("player", settle: 3)
        shoot("hca/player", "The player follows the slides")
    }

    func testTranscript() {
        page("transcript/sample-tindvik", settle: 25)
        shoot("hca/transcript", "A call read as text")
        scroll()
        shoot("hca/transcript-quotes", "Quotes and tone from the call")
        scroll(-3)
        tap("Full text", settle: 3)
        shoot("hca/transcript-text", "The full text")
    }

    func testTranscripts() {
        page("transcriptsPage", settle: 7)
        shoot("hca/transcripts", "Search inside every call")
    }

    func testStatistics() {
        page("statistics")
        shoot("hca/statistics", "Sign-ups and live audience")
        scroll()
        shoot("hca/statistics-people", "Who signed up and where they came from")
    }

    func testOtherHouses() {
        page("external", settle: 7)
        shoot("hca/other-research", "Research from other houses")
    }
}
