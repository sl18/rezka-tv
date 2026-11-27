import SwiftUI

@main
struct HDrezkaTVApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppLanguage.storageKey) private var language = AppLanguage.system.rawValue
    @State private var selectedSection: MainSection = .home

    init() {
        URLCache.shared = URLCache(memoryCapacity: 80 * 1024 * 1024, diskCapacity: 400 * 1024 * 1024)
    }

    var body: some Scene {
        WindowGroup {
            RootView(selectedSection: $selectedSection)
                .id(language)
                .environment(\.locale, AppLanguage.locale)
                .environment(AuthSession.shared)
                .environment(WatchProgressStore.shared)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                CookieVault.save()
                WatchProgressStore.shared.persist()
                WatchStats.shared.persist()
            }
        }
    }
}

struct RootView: View {
    @Binding var selectedSection: MainSection
    @Environment(AuthSession.self) private var auth

    var body: some View {
        if auth.isLoggedIn {
            ContentView(selectedSection: $selectedSection)
                .task { AchievementTracker.shared.start() }
        } else {
            LoginView()
        }
    }
}

enum MainSection: Hashable, Identifiable {
    case home, continueWatching, updates, search, roulette
    case catalog(CatalogSection)
    case collections, announcements, bookmarks, stats, settings

    var id: Self { self }

    var title: Text {
        switch self {
        case .home: Text("Главная")
        case .continueWatching: Text("Продолжить просмотр")
        case .updates: Text("Updates")
        case .search: Text("Поиск")
        case .roulette: Text("Что посмотреть?")
        case let .catalog(section): Text(section.title)
        case .collections: Text("Подборки")
        case .announcements: Text("Анонсы")
        case .bookmarks: Text("Закладки")
        case .stats: Text("Итоги")
        case .settings: Text("Настройки")
        }
    }

    var icon: String {
        switch self {
        case .home: "house"
        case .continueWatching: "play.rectangle"
        case .updates: "clock.arrow.circlepath"
        case .search: "magnifyingglass"
        case .roulette: "dice"
        case let .catalog(section): section.systemImage
        case .collections: "square.stack"
        case .announcements: "megaphone"
        case .bookmarks: "bookmark"
        case .stats: "chart.bar.fill"
        case .settings: "gearshape"
        }
    }
}
