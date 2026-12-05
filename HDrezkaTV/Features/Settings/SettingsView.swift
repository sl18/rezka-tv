import SwiftUI

struct SettingsView: View {
    private enum Options: Equatable {
        case language, quality, format
    }

    @Environment(AuthSession.self) private var auth
    @Environment(\.sectionEntryBinding) private var sectionEntryBinding

    @State private var mirror = Mirror.current.absoluteString
    @State private var mirrorStatus: String?
    @State private var foundMirrors: [URL] = []
    @State private var isSearchingMirrors = false
    @State private var quality = QualityPreference.current
    @AppStorage(StreamFormat.preferenceKey) private var streamFormat = StreamFormat.defaultFormat
    @AppStorage(FrozenVideoRecovery.key) private var recoversFrozenVideo = false
    @State private var openOptions: Options?
    @FocusState private var qualityRowFocused: Bool
    @FocusState private var formatRowFocused: Bool
    @State private var confirmLogout = false
    @State private var showAbout = false
    @State private var aboutShimmer = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var aboutCloseFocused: Bool
    @State private var parentalSheet: ParentalSheet.Mode?

    static var mirrorHint: String {
        String(
            localized:
                "Напишите на mirror@hdrezka.org, чтобы узнать актуальное зеркало, и введите его сюда.",
            bundle: AppLanguage.bundle,
            locale: AppLanguage.locale
        )
    }

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    interfaceSettings
                    accountSettings
                    ParentalSection(sheet: $parentalSheet)
                    mirrorSettings
                    helpSettings
                }
                .padding(.vertical, 26)
            }
            .frame(maxWidth: 1120)

            ZStack(alignment: .topLeading) {
                Color.clear
                if let openOptions { optionsPanel(openOptions) }
            }
            .frame(width: 380)
            .padding(.top, 26)
        }
        .padding(MediaGridLayout.contentInsets)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { quality = QualityPreference.current }
        .fullScreenCover(item: $parentalSheet) { mode in
            ParentalSheet(mode: mode)
        }
        .confirmationDialog("Выйти из аккаунта?", isPresented: $confirmLogout) {
            Button("Выйти", role: .destructive) { Task { await auth.logout() } }
        }
        .disabled(showAbout)
        .overlay {
            if showAbout { aboutPopup }
        }
    }

    private var interfaceSettings: some View {
        SettingsGroup("Приложение") {
            Button {
                openOptions = .language
            } label: {
                SettingsLabel("Language", icon: "globe", value: AppLanguage.current.title, disclosure: true)
            }
            .sectionEntryFocus()

            Button {
                quality = QualityPreference.current
                openOptions = .quality
            } label: {
                SettingsLabel("Качество по умолчанию", icon: "play.rectangle", value: qualityTitle(quality), disclosure: true)
            }
            .focused($qualityRowFocused)

            Button {
                openOptions = .format
            } label: {
                SettingsLabel("Формат потока", icon: "film", value: streamFormat.rawValue, disclosure: true)
            }
            .focused($formatRowFocused)

            Toggle(isOn: $recoversFrozenVideo) {
                SettingsLabel("Восстанавливать застывшее видео", icon: "arrow.clockwise.circle")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private func optionsPanel(_ options: Options) -> some View {
        switch options {
        case .language:
            SettingsOptions(
                title: "Language",
                options: AppLanguage.allCases,
                selection: AppLanguage.current,
                label: \.title,
                select: { language in
                    closeOptions()
                    if language != AppLanguage.current { AppLanguage.current = language }
                },
                close: closeOptions,
                leave: { if openOptions == options { openOptions = nil } }
            )
        case .quality:
            SettingsOptions(
                title: "Качество по умолчанию",
                options: QualityPreference.options,
                selection: quality,
                label: qualityTitle,
                select: { option in
                    QualityPreference.current = option
                    quality = option
                    closeOptions()
                },
                close: closeOptions,
                leave: { if openOptions == options { openOptions = nil } }
            )
        case .format:
            SettingsOptions(
                title: "Формат потока",
                options: StreamFormat.allCases,
                selection: streamFormat,
                label: \.rawValue,
                select: { format in
                    streamFormat = format
                    closeOptions()
                },
                close: closeOptions,
                leave: { if openOptions == options { openOptions = nil } }
            )
        }
    }

    private func closeOptions() {
        guard let openOptions else { return }
        self.openOptions = nil
        switch openOptions {
        case .language: sectionEntryBinding?.wrappedValue = true
        case .quality: qualityRowFocused = true
        case .format: formatRowFocused = true
        }
    }

    private func qualityTitle(_ option: String) -> String {
        guard option == "Лучшее" else { return option }
        return String(localized: "Лучшее", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
    }

    private var accountSettings: some View {
        SettingsGroup("Аккаунт") {
            SettingsLabel(
                "Статус", icon: "person.crop.circle",
                value: auth.isLoggedIn
                    ? String(localized: "Вход выполнен", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
                    : String(localized: "Не выполнен вход", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
            )
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            SettingsLabel(
                "Подписка", icon: "star",
                value: auth.isPremium
                    ? "HDrezka Premium"
                    : String(localized: "Обычный аккаунт", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
            )
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Button(role: .destructive) {
                confirmLogout = true
            } label: {
                SettingsLabel("Выйти из аккаунта", icon: "rectangle.portrait.and.arrow.right")
                    .foregroundStyle(.red)
            }
        }
    }

    private var mirrorSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsGroup("Зеркало сайта") {
                TextField("https://rezka.fi", text: $mirror)
                    .font(.system(size: 22))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit(applyMirror)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 6)

                Button(action: applyMirror) {
                    SettingsLabel("Применить зеркало", icon: "checkmark.circle")
                }

                Button {
                    Task { await findMirrors() }
                } label: {
                    HStack(spacing: 16) {
                        SettingsLabel(
                            isSearchingMirrors ? "Ищем рабочие зеркала…" : "Найти рабочее зеркало",
                            icon: "magnifyingglass"
                        )
                        if isSearchingMirrors { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(isSearchingMirrors)

                ForEach(foundMirrors, id: \.self) { url in
                    Button {
                        apply(url)
                    } label: {
                        SettingsLabel(
                            Text(verbatim: url.host() ?? url.absoluteString), icon: "link",
                            value: url == Mirror.current
                                ? String(localized: "Текущее", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
                                : String(localized: "Выбрать", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
                        )
                    }
                }
            }

            Text(mirrorStatus ?? Self.mirrorHint + " " + String(
                localized: "Сессия перенесётся на новое зеркало.",
                bundle: AppLanguage.bundle,
                locale: AppLanguage.locale
            ))
                .font(.system(size: 18))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    private var helpSettings: some View {
        SettingsGroup("Справка") {
            Button {
                showAbout = true
            } label: {
                SettingsLabel("О приложении", icon: "info.circle", disclosure: true)
            }
        }
    }

    private var aboutPopup: some View {
        let version =
            Bundle.main.object(
                forInfoDictionaryKey: "CFBundleShortVersionString"
            ) as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("REZKA for aTV")
                        .font(.system(size: 36, weight: .bold))
                    Text("v.\(version)(\(build))")
                        .font(.system(size: 26))
                }
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                    GridRow {
                        Text("Author:")
                        Text(verbatim: "github.com/mrgsdev")
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }

                    GridRow {
                        Text("Fork:")
                        Text(verbatim: "github.com/sl18")
                            .fontWeight(.semibold)
                            .foregroundStyle(.clear)
                            .overlay {
                                GeometryReader { proxy in
                                    LinearGradient(
                                        colors: [
                                            .cyan,
                                            .purple,
                                            .pink,
                                            .yellow,
                                            .cyan,
                                            .purple,
                                            .pink,
                                            .yellow,
                                            .cyan,
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                    .frame(width: proxy.size.width * 3, height: proxy.size.height)
                                    // Two identical colour cycles fill 3× the text width.
                                    // Move exactly one cycle so the reset is visually identical.
                                    .offset(x: aboutShimmer ? -proxy.size.width * 1.5 : 0)
                                }
                            }
                            .mask(Text(verbatim: "github.com/sl18").fontWeight(.semibold))
                    }
                }
                .font(.system(size: 24))
                Button("OK") { showAbout = false }
                    .frame(maxWidth: .infinity)
                    .focused($aboutCloseFocused)
            }
            .foregroundStyle(.primary)
            .padding(40)
            .frame(width: 720, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
        }
        .onAppear {
            aboutCloseFocused = true
            aboutShimmer = false
            if !reduceMotion {
                withAnimation(.linear(duration: 8).repeatForever(autoreverses: false)) {
                    aboutShimmer = true
                }
            }
        }
        .onDisappear { aboutShimmer = false }
        .onExitCommand { showAbout = false }
    }

    private func applyMirror() {
        guard let url = Mirror.normalize(mirror) else {
            mirrorStatus = String(
                localized: "Некорректный адрес",
                bundle: AppLanguage.bundle,
                locale: AppLanguage.locale
            )
            return
        }
        apply(url)
    }

    private func apply(_ url: URL) {
        Mirror.current = url
        mirror = url.absoluteString
        mirrorStatus = String(
            localized: "Сохранено: \(url.host() ?? url.absoluteString)",
            bundle: AppLanguage.bundle,
            locale: AppLanguage.locale
        )
        auth.refresh()
    }

    private func findMirrors() async {
        isSearchingMirrors = true
        mirrorStatus = nil
        foundMirrors = await Mirror.findWorking()
        isSearchingMirrors = false

        if foundMirrors.isEmpty {
            mirrorStatus =
                String(
                    localized: "Рабочих зеркал не нашли.",
                    bundle: AppLanguage.bundle,
                    locale: AppLanguage.locale
                ) + " " + Self.mirrorHint
        } else if foundMirrors.contains(Mirror.current) {
            mirrorStatus = String(
                localized: "Текущее зеркало работает. Можно выбрать и другое из найденных.",
                bundle: AppLanguage.bundle,
                locale: AppLanguage.locale
            )
        } else {
            mirrorStatus = String(
                localized: "Текущее зеркало не отвечает. Выберите одно из найденных.",
                bundle: AppLanguage.bundle,
                locale: AppLanguage.locale
            )
        }
    }
}

struct SettingsGroup<Content: View>: View {
    let title: LocalizedStringKey
    let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                .padding(.leading, 4)

            VStack(spacing: 2) {
                content
            }
            .buttonStyle(RowButtonStyle(focusScale: 1))
            .padding(6)
            .background(Brand.panel, in: RoundedRectangle(cornerRadius: 18))
        }
        .focusSection()
    }
}

struct SettingsLabel: View {
    let title: Text
    let icon: String
    let value: String?
    let disclosure: Bool

    init(_ title: LocalizedStringKey, icon: String, value: String? = nil, disclosure: Bool = false) {
        self.init(Text(title), icon: icon, value: value, disclosure: disclosure)
    }

    init(_ title: Text, icon: String, value: String? = nil, disclosure: Bool = false) {
        self.title = title
        self.icon = icon
        self.value = value
        self.disclosure = disclosure
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .frame(width: 28)
                .accessibilityHidden(true)
            title.fontWeight(.medium)
            Spacer(minLength: 20)
            if let value {
                Text(value)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if disclosure {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .font(.system(size: 23))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct SettingsOptions<Option: Hashable>: View {
    private enum FocusTarget: Hashable {
        case option(Option)
        case cancel
    }

    let title: LocalizedStringKey
    let options: [Option]
    let selection: Option
    let label: (Option) -> String
    let select: (Option) -> Void
    let close: () -> Void
    let leave: () -> Void

    @FocusState private var focusedOption: FocusTarget?

    var body: some View {
        SettingsGroup(title) {
            ForEach(options, id: \.self) { option in
                Button {
                    select(option)
                } label: {
                    HStack {
                        Text(label(option))
                        Spacer()
                        if option == selection {
                            Image(systemName: "checkmark")
                                .accessibilityHidden(true)
                        }
                    }
                    .font(.system(size: 23, weight: .medium))
                }
                .focused($focusedOption, equals: .option(option))
                .accessibilityAddTraits(option == selection ? .isSelected : [])
            }

            Button(action: close) {
                SettingsLabel("Отмена", icon: "xmark")
            }
            .focused($focusedOption, equals: .cancel)
        }
        .defaultFocus($focusedOption, .option(selection))
        .task {
            await Task.yield()
            guard !Task.isCancelled else { return }
            focusedOption = .option(selection)
        }
        .onChange(of: focusedOption) { previous, current in
            if previous != nil, current == nil { leave() }
        }
        .onExitCommand(perform: close)
    }
}
