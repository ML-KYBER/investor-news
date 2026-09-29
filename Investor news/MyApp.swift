import SwiftUI

@main struct MyApp: App {
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("language") private var language = AppLanguage.preferred

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(appearance.colorScheme)
                .environment(\.locale, language.locale)
                .environment(VideosyncAccount.shared)
        }
    }
}
