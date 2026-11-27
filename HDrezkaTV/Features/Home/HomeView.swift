import SwiftUI

@MainActor
@Observable
final class HomeModel {
    struct Shelf: Identifiable {
        let title: String
        let items: [MediaItem]
        var id: String { title }
    }

    private(set) var shelves: [Shelf] = []
    private(set) var isLoading = false
    private(set) var error: Error?
    /// Bumped per load so a superseded or cancelled load never overwrites a newer result.
    private var generation = 0
    /// What the current load has brought so far, by shelf title.
    @ObservationIgnored private var loaded: [String: [MediaItem]] = [:]
    @ObservationIgnored private var firstError: Error?

    private static var sources: [(title: String, section: CatalogSection?, filter: CatalogFilter)] {
        [
            (String(localized: "Последние поступления", bundle: AppLanguage.bundle, locale: AppLanguage.locale), nil, .last),
            (String(localized: "Популярные фильмы", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .films, .popular),
            (String(localized: "Популярные сериалы", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .series, .popular),
            (String(localized: "Сейчас смотрят", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .films, .watching),
            (String(localized: "Мультфильмы", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .cartoons, .popular),
            (String(localized: "Аниме", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .animation, .popular),
        ]
    }

    func loadIfNeeded() async {
        if shelves.isEmpty { await load() }
    }

    func load() async {
        // SwiftUI may start and immediately cancel this task on first layout; don't send that burst.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }

        generation += 1
        let current = generation
        isLoading = true
        error = nil
        loaded = [:]
        firstError = nil

        // Shelves appear as they arrive; RezkaClient limits how many requests run at once.
        // Each result goes through `receive` on the model: collected in locals captured by the group's
        // closure instead, results got lost in optimized (Release) builds and the home stayed empty.
        await withTaskGroup(of: Void.self) { group in
            for (title, section, filter) in Self.sources {
                group.addTask {
                    await self.receive(title, load: current) {
                        try await RezkaClient.shared.catalog(section, filter: filter).items
                    }
                }
            }
        }

        guard current == generation, !Task.isCancelled else { return }
        if shelves.isEmpty, let firstError {
            error = firstError
            AuthSession.shared.handle(firstError)
        }
        isLoading = false
    }

    /// Fetches one shelf and puts it in place, keeping the shelves in their fixed order.
    private func receive(_ title: String, load: Int, _ fetch: @Sendable () async throws -> [MediaItem]) async {
        let result: Result<[MediaItem], Error>
        do { result = .success(try await fetch()) } catch { result = .failure(error) }
        guard load == generation, !Task.isCancelled else { return }
        switch result {
        case let .success(items):
            loaded[title] = items
            shelves = Self.sources.map(\.title).compactMap { title in
                loaded[title].flatMap { $0.isEmpty ? nil : Shelf(title: title, items: $0) }
            }
        case let .failure(error) where !error.isCancellation:
            firstError = firstError ?? error
        default:
            break
        }
    }

}

struct HomeView: View {
    struct Sample {
        let newest: [MediaItem]
        let shelves: [HomeModel.Shelf]
    }

    var sample: Sample?
    @State private var model = HomeModel()

    private var shelves: [HomeModel.Shelf] { sample?.shelves ?? model.shelves }

    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 26) {
                NewestShelf(sampleItems: sample?.newest)

                ForEach(shelves) { shelf in
                    MediaRow(title: shelf.title, items: shelf.items, compact: true)
                }

                if sample == nil, shelves.isEmpty {
                    if let error = model.error {
                        ErrorStateView(error: error) { await model.load() }
                            .frame(maxWidth: .infinity)
                    } else if model.isLoading {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.vertical, 20)
        }
        .task {
            if sample == nil { await model.loadIfNeeded() }
        }
    }
}

private struct NewestShelf: View {
    private static let minimumShelfHeight: CGFloat = 396

    private enum Category: Int, CaseIterable, Identifiable {
        case all = 0, films = 1, series = 2, cartoons = 3, anime = 82

        var id: Self { self }

        var title: Text {
            switch self {
            case .all: Text("Все")
            case .films: Text("Фильмы")
            case .series: Text("Сериалы")
            case .cartoons: Text("Мультфильмы")
            case .anime: Text("Аниме")
            }
        }

        var kind: MediaKind? {
            switch self {
            case .all: nil
            case .films: .film
            case .series: .series
            case .cartoons: .cartoon
            case .anime: .anime
            }
        }
    }

    let sampleItems: [MediaItem]?
    @State private var category: Category = .all
    @State private var previousLoadedCategory: Category?
    @State private var itemsByCategory: [Category: [MediaItem]] = [:]
    @State private var errorsByCategory: [Category: Error] = [:]

    private var items: [MediaItem]? {
        if let sampleItems {
            guard let kind = category.kind else { return sampleItems }
            return sampleItems.filter { $0.kind == kind }
        }
        return itemsByCategory[category]
    }

    private var selection: Binding<Category> {
        Binding {
            category
        } set: { next in
            if itemsByCategory[category] != nil { previousLoadedCategory = category }
            category = next
        }
    }

    private var isLoading: Bool { items == nil && errorsByCategory[category] == nil }

    private var displayedCategory: Category {
        isLoading ? previousLoadedCategory ?? category : category
    }

    private var displayedItems: [MediaItem]? { items ?? itemsByCategory[displayedCategory] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 24) {
                Text("Новое")
                    .font(.headline.bold())
                    .fixedSize()
                Picker("Новое", selection: selection) {
                    ForEach(Category.allCases) { category in
                        category.title.tag(category)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .sectionEntryFocus()
            }
            .padding(MediaGridLayout.contentInsets)
            .id(SectionEntryAnchor.top)
            .focusSection()

            shelf
        }
        .task(id: category) {
            if sampleItems == nil, itemsByCategory[category] == nil {
                await load(category)
            }
        }
    }

    private var shelf: some View {
        Group {
            if let displayedItems, displayedItems.contains(where: ParentalControl.shared.allows) {
                MediaRow(items: displayedItems, compact: true)
                    .id(displayedCategory)
                    .overlay(alignment: .topLeading) {
                        if isLoading {
                            ProgressView()
                                .padding(10)
                                .background(.regularMaterial, in: Capsule())
                                .padding(.top, 18)
                                .padding(.leading, MediaGridLayout.contentInsets.leading + 8)
                                .allowsHitTesting(false)
                        }
                    }
            } else {
                status.frame(maxWidth: .infinity, minHeight: Self.minimumShelfHeight)
            }
        }
        // Keep the next shelf in place even when the new titles fit on fewer lines.
        .frame(minHeight: Self.minimumShelfHeight, alignment: .top)
        .animation(nil, value: displayedCategory)
    }

    @ViewBuilder
    private var status: some View {
        if let items {
            if items.isEmpty {
                EmptyStateView(text: String(localized: "Nothing yet", bundle: AppLanguage.bundle, locale: AppLanguage.locale))
            } else {
                KidModeEmptyView()
            }
        } else if let error = errorsByCategory[category] {
            let selected = category
            ErrorStateView(error: error) { await load(selected) }
        } else {
            ProgressView()
        }
    }

    private func load(_ category: Category) async {
        errorsByCategory[category] = nil
        do {
            let result = try await RezkaClient.shared.newest(section: category.rawValue)
            guard !Task.isCancelled else { return }
            itemsByCategory[category] = result
        } catch where !error.isCancellation {
            guard !Task.isCancelled else { return }
            errorsByCategory[category] = error
            AuthSession.shared.handle(error)
        } catch { }
    }
}
