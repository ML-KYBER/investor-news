import XCTest

final class FilmTour: Tour {
    private var folder = URL(filePath: "/")

    override var executionTimeAllowance: TimeInterval {
        get { 600 }
        set {}
    }

    override func setUp() async throws {
        continueAfterFailure = false
        guard let path = ProcessInfo.processInfo.environment["FILMS_DIR"] else {
            throw XCTSkip("Films are recorded by scripts/films.py")
        }
        folder = URL(filePath: path)
    }

    func testFirstRun() {
        tab("hca", settle: 8)
        tab("markets", settle: 8)
        open(["-welcomePage", "0"], settle: 7)
        take("first-run.1") {
            pause(1.5)
            tap("Next", settle: 1.8)
            tap("Make the app yours", settle: 2.5)
            tap("Next", settle: 2)
            tap("Get started", settle: 2.5)
            choose("HCA", settle: 2)
            choose("The market", settle: 2.5)
            choose("Radar", settle: 3)
        }
    }

    func testRadar() {
        page("briefing", settle: 22)
        waitForWriting()
        take("radar-briefing.1") {
            pause(3)
            glide(0.55)
            pause(2)
            glide(0.55)
            pause(2)
            glide(0.55)
            pause(2)
        }
        tab("radar", settle: 14)
        waitForWriting()
        glide(0.55)
        pause(1)
        take("radar-briefing.2") {
            pause(2.5)
            bring("Since last time")
            pause(3.5)
        }
    }

    func testWhy() {
        page("company/Vestas-Wind-Systems", settle: 12)
        take("why-a-stock-moves.1") {
            pause(3)
            bring("Why is the stock moving?")
            pause(5)
            bring("Returns")
            pause(2.5)
            bring("Key figures")
            pause(3)
        }
    }

    func testMarket() {
        tab("markets", settle: 12)
        take("market.1") {
            pause(3)
            bring("Companies today")
            pause(3)
            bring("Today's movers")
            pause(2)
        }
        page("compare", settle: 12)
        take("market.2") {
            pause(3)
            bring("Key figures")
            pause(3)
        }
    }

    func testLive() {
        page("channel/1", settle: 8)
        take("live-and-events.1") {
            pause(8)
        }
        page("event/sample-upcoming", settle: 6)
        take("live-and-events.2") {
            pause(4)
            tap("Sign up", settle: 2.5)
            let toggle = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "I accept")).firstMatch
            if !toggle.isHittable {
                glide(0.35)
            }
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            pause(1.5)
            let bar = app.navigationBars["Sign up"]
            bar.buttons.element(boundBy: bar.buttons.count - 1).tap()
            pause(4)
        }
    }

    func testNews() {
        tab("news", settle: 10)
        take("news-stories.1") {
            pause(3)
            glide(0.5)
            pause(2)
            glide(0.55)
            pause(2)
        }
        page("coverage", settle: 9)
        take("news-stories.2") {
            pause(3.5)
            glide(0.45)
            pause(3)
        }
    }

    func testValuation() {
        page("valuation", settle: 8)
        take("valuation.1") {
            pause(2.5)
            let more = app.steppers.firstMatch.buttons.element(boundBy: 1)
            for _ in 0..<3 {
                more.tap()
                pause(0.8)
            }
            pause(1.5)
            glide(0.4)
            pause(2)
            bring("Projection")
            pause(3)
            bring("Sensitivity")
            pause(3.5)
        }
    }

    func testRecording() {
        page("event/sample-recording", settle: 22)
        take("recording-and-transcript.1") {
            pause(3)
            glide(0.5)
            pause(2)
            glide(0.55)
            pause(2)
        }
        page("transcript/sample-tindvik", settle: 28)
        take("recording-and-transcript.2") {
            pause(3)
            glide(0.55)
            pause(2)
            glide(0.55)
            pause(2.5)
        }
    }

    func testSettings() {
        app.launchArguments = ["-settings", "-AppleLanguages", "(en)", "-AppleLocale", "en_GB"]
        app.launch()
        pause(7)
        take("settings.1") {
            pause(2)
            bring("Demo data", isSwitch: true)
            pause(1)
            flip("Demo data")
            pause(1.5)
            flip("Demo data")
            pause(1)
            glide(0.5)
            pause(0.5)
            tap(beginning: "Appearance", settle: 1.2)
            tap("Dark", settle: 2)
            back()
            tap(beginning: "Language", settle: 1.2)
            tap("Dansk", settle: 2)
            back()
            pause(1.5)
            let bar = app.navigationBars.firstMatch
            bar.buttons.element(boundBy: bar.buttons.count - 1).tap()
            pause(3)
            glide(0.45)
            pause(2.5)
        }
    }

    private func waitForWriting() {
        let writing = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Apple Intelligence is writing")).firstMatch
        _ = writing.waitForNonExistence(timeout: 90)
        pause(1)
    }

    private func take(_ name: String, _ actions: () -> Void) {
        write(name + ".ready")
        wait(for: name + ".go")
        actions()
        write(name + ".done")
        wait(for: name + ".stopped")
    }

    private func write(_ name: String) {
        XCTAssertNoThrow(try Data().write(to: folder.appending(path: name)))
    }

    private func wait(for name: String) {
        let deadline = Date.now.addingTimeInterval(40)
        while !FileManager.default.fileExists(atPath: folder.appending(path: name).path()), Date.now < deadline {
            pause(0.1)
        }
    }

    private func glide(_ share: Double) {
        let top = 0.2
        let bottom = top + abs(share)
        let from = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: share > 0 ? bottom : top))
        let to = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: share > 0 ? top : bottom))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: 320, thenHoldForDuration: 0.15)
    }

    private func bring(_ text: String, isSwitch: Bool = false) {
        let target = isSwitch ? app.switches.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch : element(text)
        let height = app.frame.height
        for _ in 0..<14 {
            guard target.exists else {
                glide(0.5)
                continue
            }
            let gap = target.frame.minY / height - (isSwitch ? 0.3 : 0.17)
            if gap < 0.07 { return }
            glide(min(gap, 0.6))
        }
    }

    private func flip(_ text: String) {
        let toggle = app.switches.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    private func back() {
        let button = app.navigationBars.buttons.matching(identifier: "BackButton").firstMatch
        if button.exists, button.isHittable {
            button.tap()
        }
        pause(1.2)
    }

    private func choose(_ name: String, settle: TimeInterval) {
        app.tabBars.buttons[name].firstMatch.tap()
        pause(settle)
    }
}
