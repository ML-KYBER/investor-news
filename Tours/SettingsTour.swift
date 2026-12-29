import XCTest

final class SettingsTour: Tour {
    func testWelcome() {
        let titles = ["Welcome", "What the app does", "Pick companies and habits", "What the app may do"]
        for (page, title) in titles.enumerated() {
            open(["-welcomePage", String(page)], settle: 8)
            shoot("settings/welcome-\(["start", "radar", "set-up", "permissions"][page])", title)
        }
    }

    func testSettings() {
        open(["-settings"], settle: 5)
        shoot("settings/settings", "Settings with the demo switch")
        scroll()
        shoot("settings/more", "Notifications, appearance and language")
    }

    func testStocks() {
        open(["-settings"], settle: 5)
        tap(beginning: "Your stocks", settle: 3)
        shoot("settings/your-stocks", "Edit the list of stocks")
    }

    func testAccount() {
        page("account")
        shoot("settings/account", "Profile and the sample account")
    }

    func testLogin() {
        page("login")
        shoot("settings/login", "The login with a sample account")
    }

    func testHidden() {
        page("statistics", demo: false)
        shoot("settings/hidden-statistics", "A hidden part with demo data off")
        page("account", demo: false)
        scroll()
        shoot("settings/hidden-account", "The hidden logins with demo data off")
    }
}
