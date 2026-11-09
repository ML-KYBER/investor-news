import SwiftUI
import UserNotifications

@main struct MyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("language") private var language = AppLanguage.preferred
    @AppStorage(LiveActivities.key) private var liveActivities = false
    @Environment(\.scenePhase) private var scenePhase

    init() {
        RadarProfile.migrate()
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(appearance.colorScheme)
                .environment(\.locale, language.locale)
                .environment(VideosyncAccount.shared)
                .task(id: scenePhase == .active && liveActivities) {
                    guard scenePhase == .active, liveActivities else { return }
                    while !Task.isCancelled {
                        await LiveActivities.refresh()
                        try? await Task.sleep(for: .seconds(60))
                    }
                }
        }
        .backgroundTask(.appRefresh(RadarAlerts.task)) {
            await RadarAlerts.runInBackground()
            await LiveActivities.runInBackground()
        }
        .backgroundTask(.appRefresh(LiveActivities.task)) {
            await LiveActivities.runInBackground()
        }
        .backgroundTask(.appRefresh(MorningBriefing.task)) {
            await MorningBriefing.runInBackground()
            await LiveActivities.runInBackground()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                RadarAlerts.schedule()
                LiveActivities.schedule()
                MorningBriefing.schedule()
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
