import SwiftUI

struct ContinueWatchingView: View {
    let isAtRoot: Bool
    let entryRequest: Int

    @State private var items: [MediaItem]?
    @State private var error: Error?
    @State private var removalError: String?
    @State private var lastFocusedPoster: MediaItem.ID?
    @State private var returnPoster: MediaItem.ID?
    @State private var posterToRestore: MediaItem.ID?
    @State private var loadGeneration = 0
    @FocusState private var focusedPoster: MediaItem.ID?

    private var firstPosterID: MediaItem.ID? {
        items?.first(where: ParentalControl.shared.allows)?.id
    }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("Продолжить просмотр").font(.largeTitle.bold())
                        .id(SectionEntryAnchor.top)
                    if let error {
                        ErrorStateView(error: error) { await load() }
                            .frame(maxWidth: .infinity)
                    } else if let items {
                        if items.isEmpty {
                            EmptyStateView(text: String(localized: "Nothing yet", bundle: AppLanguage.bundle, locale: AppLanguage.locale))
                                .frame(maxWidth: .infinity)
                        } else {
                            MediaGrid(items: items, posterFocus: $focusedPoster, posterToRestore: posterToRestore,
                                      actions: actions(for:))
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(MediaGridLayout.contentInsets)
                .padding(.vertical, 26)
            }
            .defaultFocus($focusedPoster, posterToRestore ?? returnPoster ?? firstPosterID, priority: .userInitiated)
            .onChange(of: entryRequest) {
                guard isAtRoot, let firstPosterID else { return }
                scroll.scrollTo(firstPosterID, anchor: .topLeading)
                posterToRestore = firstPosterID
            }
            .onChange(of: isAtRoot) { _, atRoot in
                if atRoot {
                    guard let id = returnPoster, items?.contains(where: { $0.id == id }) == true else { return }
                    scroll.scrollTo(id, anchor: .center)
                    posterToRestore = id
                    returnPoster = nil
                } else {
                    returnPoster = lastFocusedPoster
                    posterToRestore = nil
                }
            }
        }
        .onChange(of: focusedPoster) { _, id in
            guard let id else { return }
            lastFocusedPoster = id
            if posterToRestore == id { posterToRestore = nil }
        }
        .task {
            if items == nil { await load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .watchHistoryChanged)) { _ in
            Task { await load() }
        }
        .alert("Не удалось убрать", isPresented: Binding(
            get: { removalError != nil },
            set: { if !$0 { removalError = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(removalError ?? "")
        }
    }

    private func actions(for item: MediaItem) -> [CardAction] {
        guard let id = item.continueId else { return [] }
        return [CardAction(
            title: String(localized: "Убрать из «Продолжить просмотр»", bundle: AppLanguage.bundle, locale: AppLanguage.locale),
            systemImage: "trash", isDestructive: true
        ) {
            Task { await remove(item, id: id) }
        }]
    }

    private func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        do {
            let result = try await RezkaClient.shared.continueWatching()
            guard generation == loadGeneration, !Task.isCancelled else { return }
            items = result
            error = nil
        } catch where !error.isCancellation {
            guard generation == loadGeneration, !Task.isCancelled else { return }
            if items == nil { self.error = error }
            AuthSession.shared.handle(error)
        } catch { }
    }

    private func remove(_ item: MediaItem, id: String) async {
        do {
            try await RezkaClient.shared.removeFromContinue(id: id)
            loadGeneration += 1
            items?.removeAll { $0.continueId == id }
            if let postId = RezkaParser.idFromPath(item.path) {
                WatchProgressStore.shared.remove(postId: postId)
            }
            NotificationCenter.default.post(name: .watchHistoryChanged, object: nil)
        } catch {
            removalError = error.localizedDescription
            AuthSession.shared.handle(error)
        }
    }
}
