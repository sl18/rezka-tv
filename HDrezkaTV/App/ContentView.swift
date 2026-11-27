import SwiftUI

struct ContentView: View {
    @Binding var selectedSection: MainSection
    var homeSample: HomeView.Sample? = nil
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Mirror.storageKey) private var mirror: String?
    @State private var updates = UpdatesModel()
    @AppStorage("onboardingSeen") private var onboardingSeen = false
    @State private var showsTour = false
    @State private var path = NavigationPath()
    @State private var searchRequest = 0
    @FocusState private var entryFocused: Bool
    @State private var sidebarEntryCount = 0
    @State private var requestedEntryVisit: Int?
    @State private var continueEntryRequest = 0

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(
                selectedSection: selectedSection,
                importantUpdatesCount: updates.todayImportantCount,
                onEnter: { sidebarEntryCount += 1 },
                onExit: {
                    if path.isEmpty, !showsTour, scenePhase == .active {
                        requestedEntryVisit = sidebarEntryCount
                    }
                },
                select: selectSection
            )

            NavigationStack(path: $path) {
                ScrollViewReader { scroll in
                    Group {
                        if let homeSample {
                            HomeView(sample: homeSample)
                        } else {
                            sectionContent
                                .id(selectedSection)
                                .mediaDestinations()
                        }
                    }
                    .environment(\.sectionEntryBinding, $entryFocused)
                    .onChange(of: sidebarEntryCount) {
                        guard path.isEmpty else { return }
                        scroll.scrollTo(SectionEntryAnchor.top, anchor: .topLeading)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .focusSection()
            .defaultFocus($entryFocused, true, priority: .userInitiated)
        }
        .ignoresSafeArea(.container, edges: .leading)
        .task(id: requestedEntryVisit) {
            guard let requestedEntryVisit else { return }
            // Let the directional focus update finish before choosing the section's first control.
            await Task.yield()
            guard !Task.isCancelled, requestedEntryVisit == sidebarEntryCount,
                  path.isEmpty, !showsTour, scenePhase == .active else { return }
            if selectedSection == .continueWatching {
                continueEntryRequest += 1
            } else {
                entryFocused = true
            }
        }
        .task(id: mirror) {
            if homeSample == nil { await updates.reload() }
        }
        .onChange(of: scenePhase) { _, current in
            if homeSample == nil, current == .active {
                Task { await updates.load() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .watchHistoryChanged)) { _ in
            if homeSample == nil { Task { await updates.refreshContinue() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .bookmarksChanged)) { _ in
            if homeSample == nil { Task { await updates.refreshBookmarks() } }
        }
        .fullScreenCover(isPresented: $showsTour) { OnboardingView() }
        .onAppear {
            if homeSample == nil, !onboardingSeen { showsTour = true }
        }
    }

    private func selectSection(_ section: MainSection) {
        guard homeSample == nil else { return }
        if selectedSection != section {
            path = NavigationPath()
            searchRequest = 0
            selectedSection = section
        } else {
            if !path.isEmpty { path = NavigationPath() }
            if section == .search { searchRequest += 1 }
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch selectedSection {
        case .home: HomeView()
        case .continueWatching: ContinueWatchingView(isAtRoot: path.isEmpty, entryRequest: continueEntryRequest)
        case .updates: UpdatesView(model: updates)
        case .search: SearchView(focusRequest: searchRequest)
        case .roulette: RouletteView()
        case let .catalog(section): CatalogView(section: section)
        case .collections: CollectionsView()
        case .announcements: ListingView(listing: .announcements)
        case .bookmarks: BookmarksView()
        case .stats: StatsView()
        case .settings: SettingsView()
        }
    }
}

#Preview("Home", traits: .fixedLayout(width: 1920, height: 1080)) {
    ContentView(selectedSection: .constant(.home), homeSample: HomePreviewData.sample)
        .environment(\.locale, Locale(identifier: "ru"))
        .preferredColorScheme(.dark)
}

private enum HomePreviewData {
    static let sample = HomeView.Sample(
        newest: items("new", [
            ("Северный ветер", "2026, драма", .film),
            ("Последний рейс на север", "2026, триллер", .series),
            ("Город под водой", "2025, приключения", .cartoon),
            ("Тихий берег", "2026, детектив", .series),
            ("Звёзды над морем", "2026, фантастика", .anime),
            ("По ту сторону", "2025, драма", .film),
            ("Первый снег", "2026, драма", .series)
        ]),
        shelves: [
            .init(title: "Последние поступления", items: items("recent", [
                ("Полночный поезд", "2026, детектив", .film),
                ("Вторая смена", "2026, комедия", .series),
                ("За горизонтом", "2025, фантастика", .film),
                ("Летние дни", "2026, комедия", .cartoon),
                ("Белый шум", "2026, триллер", .film),
                ("Карта неба", "2026, приключения", .anime),
                ("Кадры за сценой", "2025, шоу", .show)
            ]))
        ]
    )

    private static func items(_ shelf: String, _ titles: [(title: String, subtitle: String, kind: MediaKind)]) -> [MediaItem] {
        titles.enumerated().map { index, item in
            MediaItem(path: "/preview/\(shelf)/\(index)", title: item.title, subtitle: item.subtitle,
                      posterURL: nil, kind: item.kind, badge: nil)
        }
    }
}
