import Foundation

/// Both SwiftUI labels and Foundation/UIKit strings use the selected catalog bundle.
/// System controls belonging to tvOS retain the system's language.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case english = "en"
    case russian = "ru"

    nonisolated static let storageKey = "appLanguage"
    var id: String { rawValue }

    nonisolated static var current: AppLanguage {
        get { AppLanguage(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }

    nonisolated static var resolvedCode: String {
        switch current {
        case .english: return "en"
        case .russian: return "ru"
        case .system:
            return Bundle.main.preferredLocalizations.first(where: { $0 == "en" || $0 == "ru" }) ?? "en"
        }
    }

    nonisolated static var locale: Locale { Locale(identifier: resolvedCode) }

    nonisolated static var bundle: Bundle {
        guard let path = Bundle.main.path(forResource: resolvedCode, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return .main }
        return bundle
    }

    var title: String {
        switch self {
        case .system: return String(localized: "System", bundle: Self.bundle, locale: Self.locale)
        case .english: return "English"
        case .russian: return "Русский"
        }
    }
}
