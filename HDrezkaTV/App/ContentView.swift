import SwiftUI

struct ContentView: View {
    @Binding var selectedSection: MainSection
    var sampleShelves: [HomeModel.Shelf]? = nil
    @AppStorage("onboardingSeen") private var onboardingSeen = false
    @State private var showsTour = false
    @State private var path = NavigationPath()
    @State private var searchRequest = 0

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(selectedSection: selectedSection, select: selectSection)

            NavigationStack(path: $path) {
                if let sampleShelves {
                    HomeView(sampleShelves: sampleShelves)
                } else {
                    sectionContent
                        .id(selectedSection)
                        .mediaDestinations()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea(.container, edges: .leading)
        .fullScreenCover(isPresented: $showsTour) { OnboardingView() }
        .onAppear {
            if sampleShelves == nil, !onboardingSeen { showsTour = true }
        }
    }

    private func selectSection(_ section: MainSection) {
        guard sampleShelves == nil else { return }
        if selectedSection != section || !path.isEmpty {
            path = NavigationPath()
            selectedSection = section
        }
        if section == .search { searchRequest += 1 }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch selectedSection {
        case .home: HomeView()
        case .continueWatching: ContinueWatchingView(isAtRoot: path.isEmpty)
        case .updates: UpdatesView()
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
    ContentView(selectedSection: .constant(.home), sampleShelves: HomePreviewData.shelves)
        .environment(\.locale, Locale(identifier: "ru"))
        .preferredColorScheme(.dark)
}

private enum HomePreviewData {
    static let shelves: [HomeModel.Shelf] = [
        .init(title: "Новые фильмы, сериалы, мультфильмы и аниме", items: items("new", [
            ("Северный ветер", "2026, драма", .film),
            ("Последний рейс", "2026, триллер", .series),
            ("Город под водой", "2025, приключения", .cartoon),
            ("Тихий берег", "2026, детектив", .series),
            ("Звёзды над морем", "2026, фантастика", .anime),
            ("По ту сторону", "2025, драма", .film),
            ("Первый снег", "2026, драма", .series)
        ])),
        .init(title: "Последние поступления", items: items("recent", [
            ("Полночный поезд", "2026, детектив", .film),
            ("Вторая смена", "2026, комедия", .series),
            ("За горизонтом", "2025, фантастика", .film),
            ("Летние дни", "2026, комедия", .cartoon),
            ("Белый шум", "2026, триллер", .film),
            ("Карта неба", "2026, приключения", .anime),
            ("Дом у реки", "2025, драма", .series)
        ]))
    ]

    private static func items(_ shelf: String, _ titles: [(title: String, subtitle: String, kind: MediaKind)]) -> [MediaItem] {
        titles.enumerated().map { index, item in
            MediaItem(path: "/preview/\(shelf)/\(index)", title: item.title, subtitle: item.subtitle,
                      posterURL: nil, kind: item.kind, badge: nil)
        }
    }
}
