import SwiftUI
import UniformTypeIdentifiers

// MARK: - Service host

/// The host picker is a developer tool. Every service moves together, and a
/// failed test leaves the current host untouched.
struct DomainSettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.aniTheme) private var theme

    @State private var probes: [String: DomainProbe.Result] = [:]
    @State private var testing = false
    @State private var customValidation: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                activeSummary
                hostList
                customHost
                options
            }
            .padding(.horizontal, theme.gutter)
            .padding(.vertical, 14)
            .frame(maxWidth: AniMetrics.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .background(AniBackground())
        .navigationTitle("Service host")
        .aniInlineTitle()
        .task { await testAll() }
    }

    private var activeSummary: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Circle().fill(theme.accentColor).frame(width: 7, height: 7)
                Text(settings.activeHost)
                    .font(AniType.headline)
                Spacer()
                if testing { ProgressView().controlSize(.small) }
            }

            let api = settings.activeAPIBaseURL.absoluteString
            let embed = settings.activeEmbedOrigin.absoluteString
            VStack(alignment: .leading, spacing: 6) {
                labelled("Catalogue API", api)
                labelled("Player embed", embed + "/embed/ani/…")
                labelled("Artwork", settings.values.domains.rewriteArtwork ? "rewritten to \(settings.activeHost)" : "left as returned")
                labelled("Website links", settings.activeEmbedOrigin.absoluteString)
            }

            if let result = probes[settings.activeHost] {
                Text(result.detail)
                    .font(.caption2)
                    .foregroundStyle(result.succeeded ? .secondary : Color.orange)
            }
        }
        .padding(14)
        .aniGlass(radius: 16)
    }

    private func labelled(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(AniType.eyebrow)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.monospaced())
                .foregroundStyle(Color.aniInk)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private var hostList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ani.pm hosts")
                .font(AniType.headline)

            ForEach(DomainConfiguration.supported) { domain in
                Button {
                    settings.values.domains.domain = DomainConfiguration.choice(for: domain.host)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: settings.activeHost == domain.host ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(settings.activeHost == domain.host ? theme.accentColor : Color.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(domain.label).foregroundStyle(Color.aniInk)
                            Text(domain.detail)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let probe = probes[domain.host] {
                            Text(probe.succeeded ? "\(probe.latencyMilliseconds ?? 0) ms" : "Unreachable")
                                .font(.caption2)
                                .foregroundStyle(probe.succeeded ? .secondary : Color.orange)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Button("Test all hosts") {
                Task { await testAll() }
            }
            .font(AniType.label)
            .disabled(testing)
        }
        .padding(14)
        .aniGlass(radius: 16)
    }

    private var customHost: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Allow a custom host", isOn: settings.binding(\.domains.allowCustomHost))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.aniInk)
            Text("Only a bare DNS name is accepted. HTTPS is always used.")
                .font(.footnote)
                .foregroundStyle(theme.settingsSecondary)

            TextField("mirror.example.com", text: settings.binding(\.domains.customHost))
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .disabled(!settings.values.domains.allowCustomHost)
                .onChange(of: settings.values.domains.customHost) { _, value in
                    customValidation = nil
                    guard !value.isEmpty else { return }
                    if let host = DomainConfiguration.validatedHost(value) {
                        settings.values.domains.customHost = host
                        settings.values.domains.domain = .custom
                    } else {
                        customValidation = "Enter a bare DNS name, for example mirror.example.com. Schemes, ports and paths are rejected."
                    }
                }

            if let customValidation {
                Text(customValidation)
                    .font(.caption2)
                    .foregroundStyle(Color.orange)
            } else {
                Text("Changing hosts clears cached catalogue data. Favourites, history and settings stay on this device.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .aniGlass(radius: 16)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Check hosts at launch", isOn: settings.binding(\.domains.autoFallback))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.aniInk)
            Text("If the selected host cannot be reached, AniOS tries another Ani.pm host once.")
                .font(.footnote)
                .foregroundStyle(theme.settingsSecondary)

            Button("Restore ani.pm", role: .destructive) {
                settings.values.domains = DomainSettings()
            }
            .font(AniType.label)
        }
        .padding(14)
        .aniGlass(radius: 16)
    }

    private func testAll() async {
        testing = true
        defer { testing = false }
        for domain in DomainConfiguration.supported {
            let result = await DomainProbe.probe(host: domain.host,
                                                 timeout: settings.values.network.connectionTimeout)
            probes[domain.host] = result
        }
    }
}

// MARK: - Diagnostics

struct DiagnosticsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.aniTheme) private var theme

    @State private var entries: [Diagnostics.Entry] = []
    @State private var document: AniExportDocument?
    @State private var showExporter = false

    var body: some View {
        List {
            Section {
                ForEach(["advanced.apiLogging", "advanced.playerLogging", "advanced.logLevel"]
                    .compactMap { SettingsCatalog.row(id: $0) }) { row in
                    SettingsRowView(row: row, categoryTitle: "Developer", perform: { _ in })
                }
            } footer: {
                Text("Logs stay in memory on this device. They never contain tokens, cookies or full page URLs, because the app has none of those.")
            }

            Section("Recent activity") {
                if visibleEntries.isEmpty {
                    Text("Nothing logged yet. Turn on API or player logging, then open a title.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(visibleEntries) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(entry.category.uppercased())
                                    .font(AniType.eyebrow)
                                    .foregroundStyle(entry.level == "warning" ? Color.orange : theme.accentColor)
                                Spacer()
                                Text(entry.date.formatted(date: .omitted, time: .standard))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Text(entry.message)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            Section {
                HStack {
                    Button("Refresh") { Task { await reload() } }
                    Spacer()
                }
                HStack {
                    Button("Clear log") {
                        Task {
                            await Diagnostics.shared.clear()
                            await reload()
                        }
                    }
                    Spacer()
                }
                HStack {
                    Button("Export as JSON") {
                        Task {
                            let json = await Diagnostics.shared.exportJSON()
                            document = AniExportDocument(text: json)
                            showExporter = true
                        }
                    }
                    .disabled(visibleEntries.isEmpty)
                    Spacer()
                    if let row = SettingsCatalog.row(id: "advanced.exportDiagnostics") {
                        SettingsInfoButton(row: row, categoryTitle: "Developer")
                    }
                }
            }
        }
        .navigationTitle("Diagnostics")
        .aniInlineTitle()
        .task { await reload() }
        .refreshable { await reload() }
        .fileExporter(isPresented: $showExporter,
                      document: document,
                      contentType: .json,
                      defaultFilename: "ani-diagnostics") { _ in
            document = nil
        }
    }

    private func reload() async {
        entries = Array(await Diagnostics.shared.snapshot().reversed())
    }

    /// The level only hides what exists: warnings are always kept, everything
    /// is shown at standard and verbose because AniOS has no debug tier.
    private var visibleEntries: [Diagnostics.Entry] {
        guard settings.values.advanced.logLevel == .minimal else { return entries }
        return entries.filter { $0.level == "warning" }
    }
}

// MARK: - Storage

struct StorageView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(SearchHistoryStore.self) private var history
    @Environment(\.aniTheme) private var theme

    @State private var message: String?

    var body: some View {
        List {
            Section {
                row("Library files", ByteFormatter.string(libraryBytes))
                row("Artwork disk cache", ByteFormatter.string(Int64(URLCache.shared.currentDiskUsage)))
                row("Artwork memory cache", ByteFormatter.string(Int64(URLCache.shared.currentMemoryUsage)))
                row("Favourites", "\(library.favorites.count)")
                row("History entries", "\(library.history.count)")
                row("Search history", "\(history.terms.count)")
            } header: {
                Text("On this device")
            } footer: {
                Text("Everything here belongs to this device. Ani.pm stores nothing for this app.")
            }

            Section("Retention") {
                ForEach(["storage.maxHistory", "storage.pruneFinished", "storage.autoPrune"]
                    .compactMap { SettingsCatalog.row(id: $0) }) { row in
                    SettingsRowView(row: row, categoryTitle: "Storage & Data", perform: perform)
                }
            }

            Section("Clean up") {
                ForEach(["network.clearImage", "storage.clearTemp"]
                    .compactMap { SettingsCatalog.row(id: $0) }) { row in
                    SettingsRowView(row: row, categoryTitle: "Storage & Data", perform: perform)
                }
            }
        }
        .navigationTitle("Storage")
        .aniInlineTitle()
        .alert("Done", isPresented: Binding(get: { message != nil },
                                            set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private var libraryBytes: Int64 {
        Self.directorySize(FileStore.applicationSupport().directory)
    }

    static func directorySize(_ url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: url,
                                                              includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        return total
    }

    private func perform(_ action: SettingsAction) {
        switch action {
        case .clearImageCache:
            URLCache.shared.removeAllCachedResponses()
            Task {
                await PosterLoader.shared.clear()
                message = "Artwork caches cleared."
            }
        case .clearTemporaryFiles:
            clearTemporary()
            message = "Temporary files cleared."
        default:
            break
        }
    }

    private func clearTemporary() {
        let manager = FileManager.default
        if let items = try? manager.contentsOfDirectory(at: manager.temporaryDirectory,
                                                        includingPropertiesForKeys: nil) {
            for item in items {
                try? manager.removeItem(at: item)
            }
        }
    }
}

enum ByteFormatter {
    static func string(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        return formatter.string(fromByteCount: max(0, bytes))
    }
}

// MARK: - About

struct AboutView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.aniTheme) private var theme

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        AniMark(size: 26)
                        Text("AniOS")
                            .font(.title2.weight(.bold))
                    }
                    Text("Version \(Bundle.main.appVersion) (\(Bundle.main.appBuild))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }

            Section("What this is") {
                Text("A native SwiftUI client for Ani.pm built on the site's public catalogue API and its documented player embed. Browsing, search, details, favourites and history are native; playback uses the official Ani.pm player inside a web view because the service never exposes a media URL.")
                    .font(.callout)
            }

            Section("Data") {
                Text("No accounts, no analytics, no telemetry and no third-party SDKs. Favourites, history and preferences stay on this device.")
                    .font(.callout)
            }

            Section("Service") {
                Link("Ani.pm", destination: DomainConfiguration.website(host: settings.activeHost))
                Link("Developer documentation",
                     destination: DomainConfiguration.developersURL(host: settings.activeHost))
            }

            Section("Credits") {
                Text("Catalogue data, artwork and playback are provided by Ani.pm. The app mark is an independent four-point sparkle drawn for AniOS; it is not the Ani.pm logo.")
                    .font(.callout)
                Text("Built with SwiftUI, WebKit and Foundation. No third-party libraries.")
                    .font(.callout)
            }

            Section("Not affiliated") {
                Text("AniOS is an independent client. Ani.pm provides the catalogue and player and is not responsible for this app.")
                    .font(.callout)
            }

            Section {
                NavigationLink("Licences and acknowledgements") { LicensesView() }
            }
        }
        .navigationTitle("About")
        .aniInlineTitle()
    }
}

struct LicensesView: View {
    var body: some View {
        List {
            Section("Third-party code") {
                Text("AniOS contains no third-party libraries. It is built entirely with Apple frameworks: SwiftUI, Foundation, WebKit and AVFoundation (for system media behaviour).")
                    .font(.callout)
            }

            Section("Player and catalogue") {
                Text("Playback is provided by the Ani.pm player embed and catalogue data by the Ani.pm Partner API. Their developer terms apply: embed the player unmodified, do not scrape or re-stream, do not cover or intercept its controls, and keep secret keys out of clients. AniOS uses the key-less public API and never asks for a secret key.")
                    .font(.callout)
                Link("Ani.pm developer terms", destination: URL(string: "https://ani.pm/developers")!)
            }

            Section("Artwork and metadata") {
                Text("Posters and metadata are served by Ani.pm and remain the property of their respective rights holders.")
                    .font(.callout)
            }

            Section("App mark") {
                Text("The four-point sparkle is drawn procedurally by AniOS for this app. Ani.pm's own icons are referenced for identification only and are not redistributed in this bundle.")
                    .font(.callout)
            }
        }
        .navigationTitle("Licences")
        .aniInlineTitle()
    }
}
