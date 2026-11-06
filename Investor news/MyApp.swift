import SwiftUI
import UserNotifications

@main struct MyApp: App {
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("language") private var language = AppLanguage.preferred
    @Environment(\.scenePhase) private var scenePhase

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
        .backgroundTask(.appRefresh(RadarAlerts.task)) {
            await RadarAlerts.runInBackground()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                RadarAlerts.schedule()
            case .active:
                Task {
                    await RadarAlerts.check()
                }
            default:
                break
            }
        }
    }
}
