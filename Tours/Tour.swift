import XCTest

struct Look {
    var language = "en"
    var appearance = "light"
    var textSize = "standard"

    static let standard = Look()
    static let dark = Look(appearance: "dark")
    static let danish = Look(language: "da")
    static let large = Look(textSize: "large")

    var suffix: String {
        var parts: [String] = []
        if appearance == "dark" { parts.append("dark") }
        if language == "da" { parts.append("danish") }
        if textSize == "large" { parts.append("large-text") }
        return parts.map { "-" + $0 }.joined()
    }

    var arguments: [String] {
        var arguments = [
            "-language", language,
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", language == "da" ? "da_DK" : "en_GB"
        ]
        if appearance == "dark" {
            arguments += ["-appearance", "dark"]
        }
        if textSize == "large" {
            arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        }
        return arguments
    }
}

struct Shot: Encodable {
    let file: String
    let title: String
    let area: String
    let language: String
    let appearance: String
    let textSize: String
    let route: String
}

@MainActor
class Tour: XCTestCase {
    let app = XCUIApplication()
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var look = Look.standard
    private var route = ""

    override var executionTimeAllowance: TimeInterval {
        get { 300 }
        set {}
    }

    override func setUp() async throws {
        continueAfterFailure = true
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func open(_ route: [String], look: Look = .standard, demo: Bool = true, extra: [String] = [], settle: TimeInterval = 4) {
        self.look = look
        self.route = route.joined(separator: " ")
        app.launchArguments = route + look.arguments + ["-demoData", demo ? "1" : "0"] + extra
        app.launch()
        pause(settle)
        waitForContent()
    }

    func tab(_ name: String, look: Look = .standard, extra: [String] = [], settle: TimeInterval = 6) {
        open(["-tab", name], look: look, extra: extra, settle: settle)
    }

    func page(_ name: String, look: Look = .standard, demo: Bool = true, extra: [String] = [], settle: TimeInterval = 4) {
        open(["-open", name], look: look, demo: demo, extra: extra, settle: settle)
    }

    func shoot(_ name: String, _ title: String) {
        let area = String(name.split(separator: "/").first ?? "")
        let file = name + look.suffix
        let shot = Shot(file: file, title: title, area: area, language: look.language, appearance: look.appearance, textSize: look.textSize, route: route)
        let picture = XCUIScreen.main.screenshot().pngRepresentation
        guard let folder = ProcessInfo.processInfo.environment["SHOTS_DIR"] else {
            let attachment = XCTAttachment(data: picture, uniformTypeIdentifier: "public.png")
            attachment.name = file
            attachment.lifetime = .keepAlways
            add(attachment)
            return
        }
        let url = URL(filePath: folder).appending(path: file)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try picture.write(to: url.appendingPathExtension("png"))
            try JSONEncoder().encode(shot).write(to: url.appendingPathExtension("json"))
        } catch {
            XCTFail("\(file): \(error.localizedDescription)")
        }
    }

    func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    func waitForContent(upTo limit: TimeInterval = 25) {
        let deadline = Date.now.addingTimeInterval(limit)
        while app.activityIndicators.count > 0, Date.now < deadline {
            pause(1)
        }
        pause(1)
    }

    func drag(_ share: Double, across: Double = 0.03) {
        let top = 0.18
        let bottom = top + abs(share)
        let from = springboard.coordinate(withNormalizedOffset: CGVector(dx: across, dy: share > 0 ? bottom : top))
        let to = springboard.coordinate(withNormalizedOffset: CGVector(dx: across, dy: share > 0 ? top : bottom))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: abs(share) > 0.3 ? 700 : 200, thenHoldForDuration: 0.4)
        pause(1)
    }

    func scroll(_ pages: Int = 1) {
        for _ in 0..<abs(pages) {
            drag(pages > 0 ? 0.6 : -0.6)
        }
        pause(1.5)
        waitForContent(upTo: 8)
    }

    func scroll(to text: String) {
        let target = element(text)
        let height = app.frame.height
        var tries = 0
        while !target.exists, tries < 24 {
            drag(0.55)
            tries += 1
        }
        guard target.exists else {
            XCTFail("\(text) not found")
            return
        }
        var last = -Double.infinity
        for _ in 0..<12 {
            let place = target.frame.minY / height
            if (place > 0.135 && place < 0.24) || abs(place - last) < 0.005 { break }
            last = place
            let gap = place - 0.17
            drag(gap > 0 ? (gap > 0.7 ? 0.55 : min(max(gap, 0.05), 0.29)) : max(min(gap, -0.05), -0.29))
        }
        pause(1.5)
        waitForContent(upTo: 8)
    }

    func element(_ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch
    }

    func tap(_ text: String, settle: TimeInterval = 2.5) {
        let button = app.buttons.matching(NSPredicate(format: "label == %@", text)).firstMatch
        let target = button.waitForExistence(timeout: 6) ? button : element(text)
        guard target.waitForExistence(timeout: 4) else {
            XCTFail("\(text) not found")
            return
        }
        target.tap()
        pause(settle)
        waitForContent()
    }

    func tap(beginning text: String, settle: TimeInterval = 2.5) {
        let target = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
        guard target.waitForExistence(timeout: 8) else {
            XCTFail("\(text) not found")
            return
        }
        target.tap()
        pause(settle)
        waitForContent()
    }
}
