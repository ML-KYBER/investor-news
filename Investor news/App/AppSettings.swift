import SwiftUI

enum Appearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case danish = "da"
    case english = "en"

    var id: Self { self }

    var name: String {
        switch self {
        case .danish: "Dansk"
        case .english: "English"
        }
    }

    var locale: Locale {
        switch self {
        case .danish: Locale(identifier: "da_DK")
        case .english: Locale(identifier: "en_GB")
        }
    }

    static var current: AppLanguage {
        UserDefaults.standard.string(forKey: "language").flatMap(AppLanguage.init) ?? preferred
    }

    static var preferred: AppLanguage {
        Locale.preferredLanguages.first?.hasPrefix("da") == true ? .danish : .english
    }
}
