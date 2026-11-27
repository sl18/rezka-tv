import SwiftUI

struct SearchView: View {
    let focusRequest: Int
    @Environment(\.sectionEntryBinding) private var entryBinding
    @State private var query = ""
    @State private var loader = PagedLoader()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                TextField("Фильмы, сериалы, мультфильмы", text: $query)
                    .sectionEntryFocus()
                    .frame(maxWidth: 720)
                    .id(SectionEntryAnchor.top)
                MediaGrid(items: loader.items, onReachEnd: { await loader.loadMore() })
                if loader.key != nil {
                    PagedFooter(loader: loader, emptyText: String(localized: "По запросу «\(loader.key ?? "")» ничего не найдено", bundle: AppLanguage.bundle, locale: AppLanguage.locale))
                }
            }
            .padding(MediaGridLayout.contentInsets)
            .padding(.vertical, 40)
        }
        .task(id: focusRequest) {
            guard focusRequest > 0 else { return }
            await Task.yield()
            guard !Task.isCancelled else { return }
            entryBinding?.wrappedValue = true
        }
        .task(id: query) {
            let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.count >= 2 else {
                loader.clear()
                return
            }
            guard text != loader.key else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            loader.reset(key: text) { page in
                try await RezkaClient.shared.search(text, page: page)
            }
            await loader.loadMore()
        }
    }
}
