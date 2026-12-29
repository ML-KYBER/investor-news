import SwiftUI
import TipKit

enum AppTips {
    private static let resetKey = "tipsResetPending"
    private static var isConfigured = false

    static func configure() {
        guard !isConfigured else { return }
        isConfigured = true
        if UserDefaults.standard.bool(forKey: resetKey) {
            try? Tips.resetDatastore()
            UserDefaults.standard.set(false, forKey: resetKey)
        }
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if ["-tab", "-open", "-settings"].contains(where: arguments.contains) {
            Tips.hideAllTipsForTesting()
        }
        #endif
        try? Tips.configure([.displayFrequency(.immediate)])
        NewsModeTip.isWelcomeDone = UserDefaults.standard.bool(forKey: Welcome.key)
    }

    static func welcomeFinished() {
        NewsModeTip.isWelcomeDone = true
    }

    static func resetOnNextLaunch() {
        UserDefaults.standard.set(true, forKey: resetKey)
    }
}

struct NewsModeTip: Tip {
    @Parameter static var isWelcomeDone: Bool = false

    var title: Text {
        Text("News or stocks")
    }

    var message: Text? {
        Text("Tap Stocks for stock news only. Play turns the top stories into full-screen stories.")
    }

    var image: Image? {
        Image(systemName: "newspaper")
    }

    var rules: [Rule] {
        #Rule(Self.$isWelcomeDone) { $0 == true }
    }
}

struct NewsFilterTip: Tip {
    var title: Text {
        Text("Filter the news")
    }

    var message: Text? {
        Text("Pick topics, country and day. Under Sources you choose your outlets and can hide paywalled stories.")
    }

    var image: Image? {
        Image(systemName: "line.3.horizontal.decrease")
    }

    var rules: [Rule] {
        #Rule(NewsModeTip.$isWelcomeDone) { $0 == true }
    }
}

struct ChartToolsTip: Tip {
    var title: Text {
        Text("Chart tools")
    }

    var message: Text? {
        Text("Hold two points to measure the change between them, and turn on RSI, MACD and moving averages.")
    }

    var image: Image? {
        Image(systemName: "wrench.and.screwdriver")
    }

    var rules: [Rule] {
        #Rule(NewsModeTip.$isWelcomeDone) { $0 == true }
    }
}

struct PriceAlertTip: Tip {
    @Parameter static var isChartTipDone: Bool = false

    var title: Text {
        Text("Price alerts")
    }

    var message: Text? {
        Text("Get a notification when the share reaches a price you choose.")
    }

    var image: Image? {
        Image(systemName: "bell.badge")
    }

    var rules: [Rule] {
        #Rule(NewsModeTip.$isWelcomeDone) { $0 == true }
        #Rule(Self.$isChartTipDone) { $0 == true }
    }
}
