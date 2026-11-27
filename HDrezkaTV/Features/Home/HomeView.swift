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

    private enum Source {
        /// The site's home page slider of recently added titles and episodes.
        case newest
        case catalog(CatalogSection?, CatalogFilter)

        func items() async throws -> [MediaItem] {
            switch self {
            case .newest: try await RezkaClient.shared.newest()
            case let .catalog(section, filter): try await RezkaClient.shared.catalog(section, filter: filter).items
            }
        }
    }

    private static var sources: [(String, Source)] {
        [
            (String(localized: "Новые фильмы, сериалы, мультфильмы и аниме", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .newest),
            (String(localized: "Последние поступления", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .catalog(nil, .last)),
            (String(localized: "Популярные фильмы", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .catalog(.films, .popular)),
            (String(localized: "Популярные сериалы", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .catalog(.series, .popular)),
            (String(localized: "Сейчас смотрят", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .catalog(.films, .watching)),
            (String(localized: "Мультфильмы", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .catalog(.cartoons, .popular)),
            (String(localized: "Аниме", bundle: AppLanguage.bundle, locale: AppLanguage.locale), .catalog(.animation, .popular)),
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
            for (title, source) in Self.sources {
                group.addTask {
                    await self.receive(title, load: current) { try await source.items() }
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
            shelves = Self.sources.map(\.0).compactMap { title in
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
    var sampleShelves: [HomeModel.Shelf]? = nil
    @State private var model = HomeModel()

    private var shelves: [HomeModel.Shelf] { sampleShelves ?? model.shelves }

    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 26) {
                ForEach(shelves) { shelf in
                    MediaRow(title: shelf.title, items: shelf.items, posterWidth: 180, compact: true)
                }
            }
            .padding(.vertical, 20)
        }
        .overlay {
            if sampleShelves == nil, shelves.isEmpty {
                if let error = model.error {
                    ErrorStateView(error: error) { await model.load() }
                } else {
                    ProgressView()
                }
            } else if sampleShelves == nil, ParentalControl.shared.isOn,
                      !shelves.contains(where: { $0.items.contains(where: ParentalControl.shared.allows) }) {
                KidModeEmptyView()
            }
        }
        .task {
            if sampleShelves == nil { await model.loadIfNeeded() }
        }
    }
}
