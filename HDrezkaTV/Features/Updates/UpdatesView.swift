import SwiftUI

@MainActor
@Observable
final class UpdatesModel {
    private(set) var days: [SeriesUpdateDay] = []
    private(set) var isLoading = false
    private(set) var error: Error?
    private(set) var isLoadingContinue = false
    private(set) var continueError: Error?
    private(set) var bookmarksError: Error?
    private var continueTitleIDs: Set<String> = []
    private var continueMirror: URL?
    private var continueGeneration = 0
    private var loadedMirror: URL?
    private var feedGeneration = 0
    private var bookmarksGeneration = 0
    private var bookmarkTitleIDs: Set<String> = []
    private var bookmarksMirror: URL?

    var hasImportantData: Bool {
        let mirror = Mirror.current
        return loadedMirror == mirror && continueMirror == mirror && bookmarksMirror == mirror
    }

    var todayImportantCount: Int {
        guard hasImportantData, let today = days.first(where: \.isToday) else { return 0 }
        return Set(today.updates.lazy
            .filter { ParentalControl.shared.allows($0.item) && self.isImportant($0.item) }
            .map { Self.titleID($0.item.path) }).count
    }

    func isImportant(_ item: MediaItem) -> Bool {
        isInContinueWatching(item) || isBookmarked(item)
    }

    func reload() async {
        async let feed: Void = load()
        async let watching: Void = refreshContinue()
        async let bookmarks: Void = refreshBookmarks()
        _ = await (feed, watching, bookmarks)
    }

    func refreshContinue() async {
        continueGeneration += 1
        let generation = continueGeneration
        let mirror = Mirror.current
        isLoadingContinue = true
        continueError = nil
        defer {
            if generation == continueGeneration { isLoadingContinue = false }
        }
        do {
            let items = try await RezkaClient.shared.continueWatching()
            try Task.checkCancellation()
            guard generation == continueGeneration, mirror == Mirror.current else { return }
            continueTitleIDs = Set(items.map { Self.titleID($0.path) })
            continueMirror = mirror
        } catch where !error.isCancellation {
            guard !Task.isCancelled, generation == continueGeneration, mirror == Mirror.current else { return }
            continueError = error
            AuthSession.shared.handle(error)
        } catch {}
    }

    func isInContinueWatching(_ item: MediaItem) -> Bool {
        continueMirror == Mirror.current && continueTitleIDs.contains(Self.titleID(item.path))
    }

    func isBookmarked(_ item: MediaItem) -> Bool {
        bookmarksMirror == Mirror.current && bookmarkTitleIDs.contains(Self.titleID(item.path))
    }

    func refreshBookmarks() async {
        bookmarksGeneration += 1
        let generation = bookmarksGeneration
        let mirror = Mirror.current
        bookmarksError = nil
        do {
            let folders = try await RezkaClient.shared.bookmarkFolders()
            var ids: Set<String> = []
            for folder in folders where folder.count != 0 {
                var page = 1
                while true {
                    try Task.checkCancellation()
                    guard generation == bookmarksGeneration, mirror == Mirror.current else { return }
                    let result = try await RezkaClient.shared.bookmarks(folder: folder.id, page: page)
                    ids.formUnion(result.items.map { Self.titleID($0.path) })
                    guard result.hasMore else { break }
                    page += 1
                }
            }
            try Task.checkCancellation()
            guard generation == bookmarksGeneration, mirror == Mirror.current else { return }
            bookmarkTitleIDs = ids
            bookmarksMirror = mirror
            AchievementTracker.shared.noteBookmarks(total: ids.count)
        } catch {
            guard !Task.isCancelled, !error.isCancellation, generation == bookmarksGeneration, mirror == Mirror.current else { return }
            bookmarksMirror = nil
            bookmarksError = error
        }
    }

    func counts(for dayID: SeriesUpdateDay.ID) -> (watching: Int, bookmarked: Int) {
        let mirror = Mirror.current
        guard loadedMirror == mirror, let day = days.first(where: { $0.id == dayID }) else { return (0, 0) }
        let titleIDs = Set(day.updates.lazy.filter { ParentalControl.shared.allows($0.item) }
            .map { Self.titleID($0.item.path) })
        return (
            continueMirror == mirror ? titleIDs.intersection(continueTitleIDs).count : 0,
            bookmarksMirror == mirror ? titleIDs.intersection(bookmarkTitleIDs).count : 0
        )
    }

    /// Match the title, not a dub-specific player page such as `/1733-title/84-sts.html`.
    private static func titleID(_ path: String) -> String {
        for component in path.split(separator: "/") {
            let digits = component.prefix { $0.isNumber }
            if !digits.isEmpty, component.dropFirst(digits.count).hasPrefix("-") {
                return "post:" + String(digits)
            }
        }
        return "path:" + path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    func load() async {
        feedGeneration += 1
        let generation = feedGeneration
        let mirror = Mirror.current
        isLoading = true
        error = nil
        defer {
            if generation == feedGeneration { isLoading = false }
        }
        do {
            let result = try await RezkaClient.shared.seriesUpdates()
            try Task.checkCancellation()
            // A response from the old mirror must not replace the current feed.
            guard generation == feedGeneration, mirror == Mirror.current else { return }
            days = result
            loadedMirror = mirror
        } catch where !error.isCancellation {
            guard !Task.isCancelled, generation == feedGeneration, mirror == Mirror.current else { return }
            self.error = error
            AuthSession.shared.handle(error)
        } catch {}
    }
}

struct UpdatesView: View {
    let model: UpdatesModel
    @State private var expandedByDay: [SeriesUpdateDay.ID: Bool] = [:]
    @FocusState private var focusedDay: SeriesUpdateDay.ID?
    @AppStorage("updatesOnlyContinueWatching") private var onlyImportant = false

    private var matchingDays: [SeriesUpdateDay] {
        guard onlyImportant else { return model.days }
        return model.days.compactMap { day in
            let updates = day.updates.filter {
                model.isImportant($0.item)
            }
            return updates.isEmpty ? nil : SeriesUpdateDay(dateLabel: day.dateLabel, updates: updates)
        }
    }

    private var visibleDays: [SeriesUpdateDay] {
        var days: [SeriesUpdateDay] = matchingDays.compactMap { day in
            let updates = day.updates.filter { ParentalControl.shared.allows($0.item) }
            return updates.isEmpty ? nil : SeriesUpdateDay(dateLabel: day.dateLabel, updates: updates)
        }
        if onlyImportant, model.hasImportantData, !days.contains(where: \.isToday) {
            let dateLabel = model.days.first(where: \.isToday)?.dateLabel ?? "Today"
            days.insert(SeriesUpdateDay(dateLabel: dateLabel, updates: []), at: 0)
        }
        return days
    }

    var body: some View {
        let days = visibleDays
        let initiallyExpanded = Set(days.prefix(2).map(\.id))

        VStack(alignment: .leading, spacing: 20) {
            Toggle("Only Important", isOn: $onlyImportant)
                .sectionEntryFocus()
                .fixedSize(horizontal: true, vertical: false)

            Group {
                if let error = model.error ?? (onlyImportant ? model.continueError ?? model.bookmarksError : nil) {
                    ErrorStateView(error: error) { await model.reload() }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if (model.isLoading && model.days.isEmpty)
                            || (onlyImportant && (model.isLoadingContinue || !model.hasImportantData)) {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if days.isEmpty {
                    EmptyStateView(text: emptyText)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(days) { day in
                                let isExpanded = expandedByDay[day.id] ?? initiallyExpanded.contains(day.id)
                                Section {
                                    if isExpanded {
                                        if day.updates.isEmpty {
                                            Text("Nothing yet")
                                                .font(.system(size: 20))
                                                .foregroundStyle(.secondary)
                                                .padding(.leading, 34)
                                                .padding(.vertical, 6)
                                        } else {
                                            ForEach(day.updates) { update in
                                                updateRow(update)
                                            }
                                        }
                                    }
                                } header: {
                                    dayHeader(day, isExpanded: isExpanded)
                                }
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                    }
                }
            }
        }
        .padding(.horizontal, 80)
        .padding(.vertical, 40)
    }

    private func dayHeader(_ day: SeriesUpdateDay, isExpanded: Bool) -> some View {
        let counts = model.counts(for: day.id)
        let isFocused = focusedDay == day.id
        return Button {
            expandedByDay[day.id] = !isExpanded
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .frame(width: 22)
                    .foregroundColor(isFocused ? nil : Brand.gold)
                    .accessibilityHidden(true)
                Text(day.title)
                    .foregroundColor(isFocused ? nil : Brand.gold)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                if counts.watching > 0 {
                    countLabel("\(counts.watching) from Continue Watching",
                               color: isFocused ? Color(red: 0.03, green: 0.29, blue: 0.48) : .cyan)
                }
                if counts.watching > 0 && counts.bookmarked > 0 {
                    Text(verbatim: "·")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                if counts.bookmarked > 0 {
                    countLabel("\(counts.bookmarked) from Bookmarks",
                               color: isFocused ? Color(red: 0.57, green: 0.03, blue: 0.23) : .pink)
                }
            }
            .font(.system(size: 24, weight: .bold))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .focused($focusedDay, equals: day.id)
    }

    private func countLabel(_ title: LocalizedStringKey, color: Color) -> some View {
        Text(title)
            .font(.system(size: 19, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(color)
    }

    private func updateRow(_ update: SeriesUpdate) -> some View {
        let summary = update.summary
        return NavigationLink(value: update.item) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(update.item.title)
                        .font(.system(size: 24, weight: .semibold))
                        .lineLimit(2)
                    if !summary.isEmpty {
                        Text(summary)
                            .font(.system(size: 20))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 10)
                if model.isInContinueWatching(update.item) {
                    Circle().fill(.blue).frame(width: 12, height: 12)
                        .accessibilityLabel(Text("Продолжить просмотр"))
                }
                if model.isBookmarked(update.item) {
                    Circle().fill(.red).frame(width: 12, height: 12)
                        .accessibilityLabel(Text("В закладках"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.leading, 34)
    }

    private var emptyText: String {
        if model.days.isEmpty {
            return String(localized: "No recent updates.", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
        }
        return String(localized: "Updates are hidden by parental controls.", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
    }
}
