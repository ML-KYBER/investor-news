import XCTest

final class SystemTour: Tour {
    func testHomeScreen() {
        tab("hca", look: .danish, settle: 8)
        XCUIDevice.shared.press(.home)
        pause(2)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2)
        pause(2)
        springboard.swipeLeft()
        pause(2)
        add(widget: 1)
        add(widget: 3)
        button("Done", "OK", "Færdig").tap()
        pause(10)
        shoot("system/widgets", "The widgets on the Home Screen")

        tab("hca", look: .danish, extra: ["-sampleLive", "1", "-liveActivities", "1"], settle: 12)
        XCUIDevice.shared.press(.home)
        pause(2)
        springboard.swipeLeft()
        pause(2)
        shoot("system/dynamic-island", "A live event in the Dynamic Island")
        openLockScreen()
        let allow = button("Allow", "Tillad")
        if allow.waitForExistence(timeout: 4) {
            allow.tap()
            pause(2)
        }
        shoot("system/live-activity", "The same event on the Lock Screen")
    }

    private func add(widget place: Int) {
        button("Edit", "Rediger").tap()
        pause(1)
        button("Add Widget", "Tilføj widget").tap()
        pause(3)
        let search = springboard.searchFields.firstMatch
        search.tap()
        search.typeText("Investor news")
        pause(3)
        springboard.cells.matching(NSPredicate(format: "label CONTAINS %@", "Investor news")).firstMatch.tap()
        pause(3)
        for _ in 0..<place {
            springboard.swipeLeft()
            pause(1)
        }
        springboard.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "Add Widget", "Tilføj widget")).firstMatch.tap()
        pause(3)
    }

    private func button(_ names: String...) -> XCUIElement {
        springboard.buttons.matching(NSPredicate(format: "label IN %@", names)).firstMatch
    }

    private func openLockScreen() {
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0))
        let bottom = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.9))
        top.press(forDuration: 0.1, thenDragTo: bottom)
        pause(3)
    }
}
