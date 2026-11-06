import SwiftUI
import UserNotifications

@main struct MyApp: App {
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("language") private var language = AppLanguage.preferred

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(appearance.colorScheme)
                .environment(\.locale, language.locale)
                .environment(VideosyncAccount.shared)
        }
    }
}
