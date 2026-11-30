import SwiftUI
import UniformTypeIdentifiers

extension AniTheme {
    /// Descriptions need more weight than the system's secondary grey, which is
    /// hard to read on a pale canvas and behind glass.
    var settingsSecondary: Color {
        boostsContrast ? Color.aniInk.opacity(0.92) : Color.aniInk.opacity(0.68)
    }
}

// MARK: - Settings root

/// Settings is a set of categories rather than one long list. Search reads the
/// same descriptions the rows show, so a viewer can find "skipping" or
/// "artwork cache" without knowing what the app calls it internally.
struct SettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LibraryStore.self) private var library
    @Environment(SearchHistoryStore.self) private var history
    @Environment(\.aniTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @State private var query = ""
    @State private var pendingAction: SettingsAction?
    @State private var confirmAction = false
    @State private var exportDocument: AniExportDocument?
    @State private var exportName = "ani-export"
    @State private var showExporter = false
    @State private var message: String?

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var searchResults: [SettingsSearchResult] {
        SettingsCatalog.search(trimmedQuery)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                header
                searchField
                if trimmedQuery.isEmpty {
                    categoryGrid
                } else {
                    results
                }
                footer
            }
            .padding(.horizontal, theme.gutter)
            .padding(.vertical, 14)
            .frame(maxWidth: AniMetrics.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(theme.showsScrollIndicators ? .visible : .hidden)
        .settingsDismissesKeyboard()
        .background(AniBackground())
        .confirmationDialog("Are you sure?",
                            isPresented: $confirmAction,
                            titleVisibility: .visible) {
            if let action = pendingAction {
                Button(confirmTitle(action), role: .destructive) {
                    perform(action)
                    pendingAction = nil
                }
            }
            Button("Cancel", role: .cancel) { pendingAction = nil }
        } message: {
            Text(confirmMessage)
        }
        .alert("Done", isPresented: Binding(get: { message != nil },
                                            set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
        .fileExporter(isPresented: $showExporter,
                      document: exportDocument,
                      contentType: .json,
                      defaultFilename: exportName) { _ in
            exportDocument = nil
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            if settings.values.appearance.showWordmark {
                AniWordmark()
            }
            Text("Make AniOS yours")
                .font(.system(.largeTitle, design: .default, weight: .bold))
                .foregroundStyle(Color.aniInk)
            Text("Choose a category, or search for something specific.")
                .font(.callout)
                .foregroundStyle(theme.settingsSecondary)
        }
        .padding(.top, 4)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(theme.settingsSecondary)
            TextField("Search settings", text: $query)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityLabel("Search settings")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(theme.settingsSecondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .settingsSurface(radius: 14, interactive: true)
    }

    // MARK: Categories

    private var categoryGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 280, maximum: 460), spacing: 12)],
                  alignment: .leading,
                  spacing: 12) {
            ForEach(SettingsCatalog.categories) { category in
                NavigationLink {
                    SettingsCategoryView(category: category, perform: request)
                } label: {
                    SettingsCategoryCard(category: category)
                }
                .buttonStyle(SettingsCardButtonStyle())
            }
        }
    }

    private var results: some View {
        Group {
            if searchResults.isEmpty {
                ContentUnavailableView {
                    Label("No matching settings", systemImage: "magnifyingglass")
                } description: {
                    Text("Try a word such as “motion”, “subtitles” or “cache”.")
                }
                .padding(.top, 18)
            } else {
                LazyVStack(alignment: .leading, spacing: 16) {
                    Text("\(searchResults.reduce(0) { $0 + $1.rows.count }) settings found")
                        .font(.caption)
                        .foregroundStyle(theme.settingsSecondary)
                    ForEach(searchResults) { result in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: result.category.symbol)
                                    .foregroundStyle(colorScheme == .light ? Color.aniInk : theme.accentColor)
                                Text(result.category.title)
                                    .font(AniType.headline)
                                    .foregroundStyle(Color.aniInk)
                                Spacer(minLength: 8)
                                Text(result.sectionTitles.prefix(2).joined(separator: " · "))
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            }
                            SettingsRowGroup(rows: result.rows,
                                             categoryTitle: result.category.title,
                                             perform: request)
                        }
                    }
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AniOS \(Bundle.main.appVersion) (\(Bundle.main.appBuild))")
                .font(AniType.caption)
                .foregroundStyle(theme.settingsSecondary)
            Text("An independent client for Ani.pm. No accounts, no analytics, no telemetry.")
                .font(.caption2)
                .foregroundStyle(theme.settingsSecondary)
            NavigationLink("Licences and acknowledgements") {
                LicensesView()
            }
            .font(AniType.label)
        }
        .padding(.top, 10)
    }

    // MARK: Actions

    private func request(_ action: SettingsAction) {
        switch action {
        case .clearHistory, .clearFavorites, .resetAll, .clearAllLocalData:
            if settings.values.privacy.confirmDestructive {
                pendingAction = action
                confirmAction = true
            } else {
                perform(action)
            }
        default:
            perform(action)
        }
    }

    private func confirmTitle(_ action: SettingsAction) -> String {
        switch action {
        case .clearHistory: return "Clear history"
        case .clearFavorites: return "Clear favourites"
        case .resetAll: return "Reset everything"
        case .clearAllLocalData: return "Remove local data"
        default: return "Continue"
        }
    }

    private var confirmMessage: String {
        switch pendingAction {
        case .resetAll:
            return "Every preference returns to its default. Your library is untouched."
        case .clearAllLocalData:
            return "Favourites, history and search history on this device are removed. Ani.pm is not affected."
        default:
            return "This only affects data stored on this device."
        }
    }

    private func perform(_ action: SettingsAction) {
        switch action {
        case .clearImageCache:
            Task {
                await PosterLoader.shared.clear()
                message = "Artwork cache cleared."
            }
        case .clearTemporaryFiles:
            Self.clearTemporaryFiles()
            message = "Temporary files cleared."
        case .clearSearchHistory:
            history.clear()
            message = "Search history cleared."
        case .clearHistory:
            library.clearHistory()
            message = "Viewing history cleared."
        case .clearFavorites:
            library.clearFavorites()
            message = "Favourites cleared."
        case .exportDiagnostics:
            Task {
                let json = await Diagnostics.shared.exportJSON()
                presentExport(json, name: "ani-diagnostics")
            }
        case .exportLibrary:
            presentExport(library.exportJSON(), name: "ani-library")
        case .resetAll:
            settings.resetAll()
            message = "Settings reset to defaults."
        case .clearAllLocalData:
            library.clearAll()
            history.clear()
            Task { await Diagnostics.shared.clear() }
            message = "Local data removed."
        }
    }

    private func presentExport(_ text: String, name: String) {
        exportDocument = AniExportDocument(text: text)
        exportName = name
        showExporter = true
    }

    private static func clearTemporaryFiles() {
        let manager = FileManager.default
        if let items = try? manager.contentsOfDirectory(at: manager.temporaryDirectory,
                                                        includingPropertiesForKeys: nil) {
            for item in items {
                try? manager.removeItem(at: item)
            }
        }
    }
}

// MARK: - Category screen

struct SettingsCategoryView: View {
    let category: SettingsCategory
    let perform: (SettingsAction) -> Void

    @Environment(\.aniTheme) private var theme

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                header
                ForEach(category.sections) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        if let title = section.title {
                            Text(theme.uppercaseHeaders ? title.uppercased() : title)
                                .font(AniType.headline)
                                .foregroundStyle(Color.aniInk)
                                .padding(.horizontal, 4)
                        }
                        if let summary = section.summary {
                            Text(summary)
                                .font(.caption)
                                .foregroundStyle(theme.settingsSecondary)
                                .padding(.horizontal, 4)
                        }
                        SettingsRowGroup(rows: section.rows,
                                         categoryTitle: category.title,
                                         perform: perform)
                    }
                }
            }
            .padding(.horizontal, theme.gutter)
            .padding(.vertical, 14)
            .frame(maxWidth: AniMetrics.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(theme.showsScrollIndicators ? .visible : .hidden)
        .settingsDismissesKeyboard()
        .background(AniBackground())
        .navigationTitle(category.title)
        .aniInlineTitle()
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            SettingsCategoryIcon(symbol: category.symbol, size: 42)
            VStack(alignment: .leading, spacing: 4) {
                Text(category.summary)
                    .font(.callout)
                    .foregroundStyle(theme.settingsSecondary)
                Text("\(category.rows.count) settings")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.top, 3)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsSurface(radius: 20)
    }
}

// MARK: - Category card

struct SettingsCategoryCard: View {
    let category: SettingsCategory
    @Environment(\.aniTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            SettingsCategoryIcon(symbol: category.symbol)
            VStack(alignment: .leading, spacing: 3) {
                Text(category.title)
                    .font(.headline)
                    .foregroundStyle(Color.aniInk)
                Text(category.summary)
                    .font(.footnote)
                    .foregroundStyle(theme.settingsSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(category.rows.count) settings")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 2)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .padding(15)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .settingsSurface(radius: 20, interactive: true)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens \(category.title) settings.")
    }
}

struct SettingsCategoryIcon: View {
    let symbol: String
    var size: CGFloat = 38
    @Environment(\.aniTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(colorScheme == .light ? Color.aniOnAccent : theme.accentColor)
            .frame(width: size, height: size)
            .background(theme.accentColor.opacity(colorScheme == .light ? 0.24 : 0.16),
                        in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

// MARK: - Row group

struct SettingsRowGroup: View {
    let rows: [SettingsRow]
    var categoryTitle: String?
    let perform: (SettingsAction) -> Void

    @Environment(\.aniTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                SettingsRowView(row: row,
                                categoryTitle: categoryTitle,
                                perform: perform)
                    .padding(.horizontal, 15)
                if index < rows.count - 1, theme.showsDividers {
                    Rectangle()
                        .fill(Color.aniHairline.opacity(theme.hairlineOpacity))
                        .frame(height: 1)
                        .padding(.leading, 15)
                }
            }
        }
        .padding(.vertical, 3)
        .settingsSurface(radius: 20)
    }
}

// MARK: - Row

struct SettingsRowView: View {
    let row: SettingsRow
    var categoryTitle: String?
    let perform: (SettingsAction) -> Void

    @Environment(SettingsStore.self) private var settings
    @Environment(\.aniTheme) private var theme

    var body: some View {
        Group {
            switch row.kind {
            case .toggle:
                HStack(alignment: .top, spacing: 10) {
                    labels()
                    Spacer(minLength: 8)
                    control
                    infoButton
                }
            case .choice:
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        labels()
                        Spacer(minLength: 8)
                        control
                        infoButton
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 10) {
                            labels()
                            Spacer(minLength: 8)
                            infoButton
                        }
                        HStack(spacing: 8) {
                            Spacer(minLength: 0)
                            control
                        }
                    }
                }
            case .number, .text:
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 10) {
                        labels()
                        Spacer(minLength: 8)
                        infoButton
                    }
                    control
                        .padding(.trailing, 4)
                }
            case .action:
                HStack(alignment: .center, spacing: 8) {
                    Button(role: row.destructive ? .destructive : nil) {
                        if let action = row.action { perform(action) }
                    } label: {
                        HStack(spacing: 8) {
                            labels(tint: row.destructive ? Color.red : Color.aniInk)
                            Spacer(minLength: 8)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    infoButton
                }
            case .navigation:
                HStack(alignment: .center, spacing: 8) {
                    NavigationLink {
                        SettingsDestinationView(destination: row.destination ?? .about)
                    } label: {
                        HStack(spacing: 8) {
                            labels()
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    infoButton
                }
            case .link:
                HStack(alignment: .center, spacing: 8) {
                    Link(destination: DomainConfiguration.website(host: settings.activeHost,
                                                                  path: row.linkPath)) {
                        HStack(spacing: 8) {
                            labels()
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    infoButton
                }
            case .information:
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(row.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.aniInk)
                    Spacer(minLength: 8)
                    Text(settingsRowValue(row, settings) ?? "")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(theme.settingsSecondary)
                        .multilineTextAlignment(.trailing)
                    infoButton
                }
            }
        }
        .padding(.vertical, 9)
    }

    private func labels(tint: Color = Color.aniInk) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(row.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
            if row.kind != .information, !row.summary.isEmpty {
                Text(row.summary)
                    .font(.footnote)
                    .foregroundStyle(theme.settingsSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var control: some View {
        if let content = row.content {
            content(settings)
                .fixedSize()
        }
    }

    private var infoButton: some View {
        SettingsInfoButton(row: row,
                           categoryTitle: categoryTitle,
                           value: settingsRowValue(row, settings))
    }
}

/// The information panel's current value. The active host is derived from the
/// chosen domain rather than stored, so it is resolved here.
@MainActor
func settingsRowValue(_ row: SettingsRow, _ settings: SettingsStore) -> String? {
    if row.id == "domains.active" { return settings.activeHost }
    return row.valueText?(settings)
}

// MARK: - Information button and panel

struct SettingsInfoButton: View {
    let row: SettingsRow
    var categoryTitle: String?
    var value: String?

    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 17, weight: .regular))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(SettingsInfoButtonStyle())
        .accessibilityLabel("About \(row.title)")
        .accessibilityHint("Explains what this setting does.")
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            SettingsInfoPanel(row: row, categoryTitle: categoryTitle, value: value)
                .settingsInfoPresentation()
        }
    }
}

struct SettingsInfoButtonStyle: ButtonStyle {
    @Environment(\.aniTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.isPressed ? Color.aniInk : theme.settingsSecondary)
            .background {
                Circle()
                    .fill(configuration.isPressed ? theme.accentColor.opacity(0.18) : Color.clear)
            }
    }
}

struct SettingsInfoPanel: View {
    let row: SettingsRow
    var categoryTitle: String?
    var value: String?

    @Environment(\.aniTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle")
                    .font(.title3)
                    .foregroundStyle(colorScheme == .light ? Color.aniInk : theme.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    if let categoryTitle {
                        Text(categoryTitle.uppercased())
                            .font(AniType.eyebrow)
                            .tracking(0.6)
                            .foregroundStyle(theme.settingsSecondary)
                    }
                    Text(row.title)
                        .font(.headline)
                        .foregroundStyle(Color.aniInk)
                }
                Spacer(minLength: 8)
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(theme.settingsSecondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            if row.kind != .information {
                Text(row.summary)
                    .font(.callout)
                    .foregroundStyle(Color.aniInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let value, row.kind != .action, row.kind != .navigation, row.kind != .link {
                HStack(spacing: 8) {
                    Text("Current value")
                        .font(.caption)
                        .foregroundStyle(theme.settingsSecondary)
                    Spacer(minLength: 8)
                    Text(value)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Color.aniInk)
                        .multilineTextAlignment(.trailing)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(Color.aniSurfaceRaised.opacity(0.7),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Text(row.details)
                .font(.callout)
                .foregroundStyle(theme.settingsSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            Text(footnote)
                .font(.caption2)
                .foregroundStyle(theme.settingsSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .settingsInfoWidth()
        .settingsInfoAlignment()
    }

    private var footnote: String {
        switch row.kind {
        case .action: return "You will be asked before anything that cannot be undone."
        case .navigation: return "Opens a full screen with more detail."
        case .link: return "Opens in your browser."
        case .information: return "Information only. Nothing changes."
        case .toggle, .choice, .number, .text:
            return "Changes apply straight away and are saved on this device."
        }
    }
}

extension View {
    /// A sheet on iPhone, a popover on iPad and Mac.
    @ViewBuilder
    func settingsInfoPresentation() -> some View {
        #if os(iOS)
        self
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationCompactAdaptation(.sheet)
            .presentationBackground(Color.aniSurface)
        #else
        self
        #endif
    }

    @ViewBuilder
    func settingsInfoWidth() -> some View {
        #if os(macOS)
        self.frame(width: 340)
        #else
        self.frame(maxWidth: 440)
        #endif
    }

    @ViewBuilder
    func settingsInfoAlignment() -> some View {
        #if os(iOS)
        self.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        #else
        self
        #endif
    }

    @ViewBuilder
    func settingsDismissesKeyboard() -> some View {
        #if os(iOS)
        self.scrollDismissesKeyboard(.interactively)
        #else
        self
        #endif
    }
}

// MARK: - Surfaces

/// One visual abstraction for the whole screen. On iOS 26 and macOS 26 the
/// surface is Liquid Glass; on iOS 17/18 and macOS 14 it is a solid outlined
/// panel with the same radius, spacing and hierarchy. Reducing transparency
/// always selects the outlined panel, because glass that ignores that setting
/// would be inaccessible.
struct SettingsSurface: ViewModifier {
    var radius: CGFloat = 20
    var interactive = false

    @Environment(\.aniTheme) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *), theme.usesGlass, !theme.reducesTransparency {
            if interactive {
                content.glassEffect(.regular.interactive(), in: theme.shape(radius))
            } else {
                content.glassEffect(.regular, in: theme.shape(radius))
            }
        } else {
            content
                .background {
                    theme.shape(radius)
                        .fill(theme.usesGlass && !theme.reducesTransparency
                              ? AnyShapeStyle(.ultraThinMaterial)
                              : AnyShapeStyle(Color.aniSurface))
                }
                .overlay {
                    theme.shape(radius)
                        .strokeBorder(Color.aniHairline.opacity(theme.hairlineOpacity), lineWidth: 1)
                }
        }
    }
}

extension View {
    func settingsSurface(radius: CGFloat = 20, interactive: Bool = false) -> some View {
        modifier(SettingsSurface(radius: radius, interactive: interactive))
    }
}

struct SettingsCardButtonStyle: ButtonStyle {
    @Environment(\.aniTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(theme.reducedMotion ? nil : .easeOut(duration: 0.12),
                       value: configuration.isPressed)
    }
}

// MARK: - Destinations

struct SettingsDestinationView: View {
    let destination: SettingsDestination

    var body: some View {
        switch destination {
        case .domains: DomainSettingsView()
        case .diagnostics: DiagnosticsView()
        case .storage: StorageView()
        case .about: AboutView()
        case .licences: LicensesView()
        }
    }
}

// MARK: - Export

struct AniExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    let text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        let data = configuration.file.regularFileContents ?? Data()
        text = String(data: data, encoding: .utf8) ?? ""
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

enum BuildStamp {
    static var date: String {
        let info = Bundle.main.infoDictionary
        let value = info?["AniBuildDate"] as? String
        return value ?? "local build"
    }
}
