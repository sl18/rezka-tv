import SwiftUI

@main
struct HDrezkaTVApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppLanguage.storageKey) private var language = AppLanguage.system.rawValue
    @State private var selectedTab = "home"

    init() {
        URLCache.shared = URLCache(memoryCapacity: 80 * 1024 * 1024, diskCapacity: 400 * 1024 * 1024)
    }

    var body: some Scene {
        WindowGroup {
            RootView(selectedTab: $selectedTab)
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
    @Binding var selectedTab: String
    @Environment(AuthSession.self) private var auth

    var body: some View {
        if auth.isLoggedIn {
            MainTabView(selectedTab: $selectedTab)
                .task { AchievementTracker.shared.start() }
        } else {
            LoginView()
        }
    }
}

struct MainTabView: View {
    @Binding var selectedTab: String
    @AppStorage("onboardingSeen") private var onboardingSeen = false
    @State private var showsTour = false

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Главная", systemImage: "house", value: "home") {
                NavigationStack { HomeView().mediaDestinations() }
            }
            Tab("Updates", systemImage: "clock.arrow.circlepath", value: "updates") {
                NavigationStack { UpdatesView().mediaDestinations() }
            }
            Tab(value: "search", role: .search) {
                NavigationStack { SearchView().mediaDestinations() }
            }
            Tab("Что посмотреть?", systemImage: "dice", value: "roulette") {
                NavigationStack { RouletteView().mediaDestinations() }
            }
            ForEach(CatalogSection.allCases) { section in
                Tab(section.title, systemImage: section.systemImage, value: "catalog-" + section.id) {
                    NavigationStack { CatalogView(section: section).mediaDestinations() }
                }
            }
            Tab("Подборки", systemImage: "square.stack", value: "collections") {
                NavigationStack { CollectionsView().mediaDestinations() }
            }
            Tab("Закладки", systemImage: "bookmark", value: "bookmarks") {
                NavigationStack { BookmarksView().mediaDestinations() }
            }
            Tab("Итоги", systemImage: "chart.bar.fill", value: "stats") {
                NavigationStack { StatsView().mediaDestinations() }
            }
            Tab("Настройки", systemImage: "gearshape", value: "settings") {
                NavigationStack { SettingsView() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        // The tour, once after signing in; Settings opens it again.
        .fullScreenCover(isPresented: $showsTour) { OnboardingView() }
        .onAppear { if !onboardingSeen { showsTour = true } }
    }
}
