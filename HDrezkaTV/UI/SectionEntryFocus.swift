import SwiftUI

enum SectionEntryAnchor: Hashable { case top }

private struct SectionEntryBindingKey: EnvironmentKey {
    static let defaultValue: FocusState<Bool>.Binding? = nil
}

extension EnvironmentValues {
    var sectionEntryBinding: FocusState<Bool>.Binding? {
        get { self[SectionEntryBindingKey.self] }
        set { self[SectionEntryBindingKey.self] = newValue }
    }
}

extension View {
    func sectionEntryFocus(_ isEntry: Bool = true) -> some View {
        modifier(SectionEntryFocus(isEntry: isEntry))
    }
}

private struct SectionEntryFocus: ViewModifier {
    @Environment(\.sectionEntryBinding) private var binding
    let isEntry: Bool

    func body(content: Content) -> some View {
        if isEntry, let binding {
            content.focused(binding)
        } else {
            content
        }
    }
}
