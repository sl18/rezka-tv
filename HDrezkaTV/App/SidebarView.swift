import SwiftUI

struct SidebarView: View {
    let selectedSection: MainSection
    let focusedSection: FocusState<MainSection?>.Binding
    var importantUpdatesCount = 0
    var onEnter: () -> Void = {}
    var onExit: () -> Void = {}
    let select: (MainSection) -> Void

    private static let groups: [[MainSection]] = [
        [.home, .continueWatching, .updates, .search],
        [.roulette] + CatalogSection.allCases.map(MainSection.catalog) + [.collections, .announcements],
        [.bookmarks, .stats, .settings]
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Self.groups.indices, id: \.self) { index in
                        if index > 0 {
                            Rectangle()
                                .fill(Brand.stroke)
                                .frame(height: 1)
                                .padding(.horizontal, 12)
                        }
                        VStack(spacing: 3) {
                            ForEach(Self.groups[index]) { section in
                                row(section)
                            }
                        }
                    }
                }
                .padding(12)
            }
            .scrollIndicators(.hidden)

            if importantUpdatesCount > 0 {
                updatesHint
            }
        }
        .frame(width: 288)
        .background {
            Rectangle()
                .fill(Brand.panel)
                .ignoresSafeArea(.container, edges: .vertical)
        }
        .focusSection()
        .defaultFocus(focusedSection, selectedSection, priority: .userInitiated)
        .onChange(of: focusedSection.wrappedValue) { previous, current in
            guard let current else {
                if previous != nil { onExit() }
                return
            }
            if previous == nil {
                onEnter()
                // Reenter the current section even if the focus engine picked a nearer row.
                if current != selectedSection { focusedSection.wrappedValue = selectedSection }
            } else if current != selectedSection {
                select(current)
            }
        }
    }

    private var updatesHint: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Brand.gold)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("Глянь в обновы")
                    .font(.system(size: 20, weight: .semibold))
                Text("\(importantUpdatesCount) series today")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private func row(_ section: MainSection) -> some View {
        let isSelected = section == selectedSection
        return Button {
            select(section)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: section.icon)
                    .font(.system(size: 20, weight: .medium))
                    .frame(width: 28)
                section.title
                    .font(.system(size: 21, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 12)
        }
        .buttonStyle(SidebarButtonStyle(isSelected: isSelected))
        .focused(focusedSection, equals: section)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SidebarButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration, isSelected: isSelected)
    }

    private struct Row: View {
        let configuration: Configuration
        let isSelected: Bool
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .foregroundStyle(isFocused ? Color.black : Color.primary.opacity(isSelected ? 1 : 0.82))
                .background(
                    isFocused ? Color.white : isSelected ? Brand.focused : .clear,
                    in: RoundedRectangle(cornerRadius: 10)
                )
                .contentShape(RoundedRectangle(cornerRadius: 10))
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
        }
    }
}

#Preview("Sidebar", traits: .fixedLayout(width: 380, height: 900)) {
    @Previewable @State var selection = MainSection.continueWatching
    @Previewable @FocusState var focusedSection: MainSection?

    SidebarView(selectedSection: selection, focusedSection: $focusedSection, importantUpdatesCount: 3) { selection = $0 }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.1))
        .environment(\.locale, Locale(identifier: "ru"))
        .preferredColorScheme(.dark)
}
