import SwiftUI

struct SettingsView: View {
    @Environment(AuthSession.self) private var auth

    @State private var mirror = Mirror.current.absoluteString
    @State private var mirrorStatus: String?
    @State private var foundMirrors: [URL] = []
    @State private var isSearchingMirrors = false
    @State private var quality = QualityPreference.current
    @State private var showQuality = false
    @State private var showLanguage = false
    @State private var confirmLogout = false
    @State private var showAbout = false
    @State private var aboutShimmer = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var aboutCloseFocused: Bool
    @State private var parentalSheet: ParentalSheet.Mode?
    @State private var showsTour = false

    static var mirrorHint: String {
        String(
            localized:
                "Напишите на mirror@hdrezka.org, чтобы узнать актуальное зеркало, и введите его сюда.",
            bundle: AppLanguage.bundle,
            locale: AppLanguage.locale
        )
    }

    var body: some View {
        Form {
            Section("Language") {
                Button {
                    showLanguage = true
                } label: {
                    LabeledContent("Language", value: AppLanguage.current.title)
                }
                .sectionEntryFocus()
            }
            .id(SectionEntryAnchor.top)

            Section("Аккаунт") {
                LabeledContent(
                    "Статус",
                    value: auth.isLoggedIn
                        ? String(
                            localized: "Вход выполнен",
                            bundle: AppLanguage.bundle,
                            locale: AppLanguage.locale
                        )
                        : String(
                            localized: "Не выполнен вход",
                            bundle: AppLanguage.bundle,
                            locale: AppLanguage.locale
                        )
                )
                LabeledContent(
                    "Подписка",
                    value: auth.isPremium
                        ? "HDrezka Premium"
                        : String(
                            localized: "Обычный аккаунт",
                            bundle: AppLanguage.bundle,
                            locale: AppLanguage.locale
                        )
                )
                Button("Выйти из аккаунта", role: .destructive) { confirmLogout = true }
            }

            Section {
                TextField("https://rezka.fi", text: $mirror)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit(applyMirror)
                Button("Применить зеркало", action: applyMirror)
                Button {
                    Task { await findMirrors() }
                } label: {
                    HStack {
                        Text(isSearchingMirrors ? "Ищем рабочие зеркала…" : "Найти рабочее зеркало")
                        if isSearchingMirrors {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isSearchingMirrors)
                ForEach(foundMirrors, id: \.self) { url in
                    Button {
                        apply(url)
                    } label: {
                        LabeledContent(
                            url.host() ?? url.absoluteString,
                            value: url == Mirror.current
                                ? String(
                                    localized: "Текущее",
                                    bundle: AppLanguage.bundle,
                                    locale: AppLanguage.locale
                                )
                                : String(
                                    localized: "Выбрать",
                                    bundle: AppLanguage.bundle,
                                    locale: AppLanguage.locale
                                )
                        )
                    }
                }
            } header: {
                Text("Зеркало сайта")
            } footer: {
                Text(
                    mirrorStatus ?? Self.mirrorHint + " "
                        + String(
                            localized: "Сессия перенесётся на новое зеркало.",
                            bundle: AppLanguage.bundle,
                            locale: AppLanguage.locale
                        )
                )
            }

            Section("Воспроизведение") {
                Button {
                    quality = QualityPreference.current
                    showQuality = true
                } label: {
                    LabeledContent(
                        "Качество по умолчанию",
                        value: quality == "Лучшее"
                            ? String(
                                localized: "Лучшее",
                                bundle: AppLanguage.bundle,
                                locale: AppLanguage.locale
                            ) : quality
                    )
                }
            }

            ParentalSection(sheet: $parentalSheet)

            Section {
                Button("Знакомство с REZKA") { showsTour = true }
                Button("О приложении") { showAbout = true }
            }
        }
        .navigationTitle("Настройки")
        .onAppear { quality = QualityPreference.current }
        .fullScreenCover(isPresented: $showLanguage) {
            LanguageSelectionView()
        }
        .fullScreenCover(isPresented: $showQuality) {
            QualitySelectionView(selection: $quality)
        }
        .fullScreenCover(item: $parentalSheet) { mode in
            ParentalSheet(mode: mode)
        }
        .fullScreenCover(isPresented: $showsTour) { OnboardingView() }
        .confirmationDialog("Выйти из аккаунта?", isPresented: $confirmLogout) {
            Button("Выйти", role: .destructive) { Task { await auth.logout() } }
        }
        .disabled(showAbout)
        .overlay {
            if showAbout { aboutPopup }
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

/// The TV form's automatic picker can obscure the screen and commit unintended
/// values. Here only an explicit button press persists a choice; focus never does.
private struct QualitySelectionView: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedQuality: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Качество по умолчанию").font(.title2.bold())
            ForEach(QualityPreference.options, id: \.self) { option in
                Button {
                    QualityPreference.current = option
                    selection = option
                    dismiss()
                } label: {
                    HStack {
                        Text(
                            option == "Лучшее"
                                ? String(
                                    localized: "Лучшее",
                                    bundle: AppLanguage.bundle,
                                    locale: AppLanguage.locale
                                ) : option
                        )
                        Spacer()
                        if option == selection { Image(systemName: "checkmark") }
                    }
                }
                .focused($focusedQuality, equals: option)
            }
            Button("Cancel") { dismiss() }
        }
        .frame(width: 650)
        .padding(60)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .onAppear { focusedQuality = selection }
        .onExitCommand { dismiss() }
    }
}

private struct LanguageSelectionView: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedLanguage: AppLanguage?

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Language").font(.title2.bold())
            ForEach(AppLanguage.allCases) { language in
                Button {
                    dismiss()
                    AppLanguage.current = language
                } label: {
                    HStack {
                        Text(language.title)
                        Spacer()
                        if language == AppLanguage.current { Image(systemName: "checkmark") }
                    }
                }
                .focused($focusedLanguage, equals: language)
            }
            Button("Отмена") { dismiss() }
        }
        .frame(width: 650)
        .padding(60)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .onAppear { focusedLanguage = AppLanguage.current }
        .onExitCommand { dismiss() }
    }
}
