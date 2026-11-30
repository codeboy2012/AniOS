import SwiftUI

@main
struct AniOSApp: App {
    @State private var settings = SettingsStore()
    @State private var library = LibraryStore(store: .applicationSupport())

    var body: some Scene {
        WindowGroup {
            root
        }
        #if os(macOS)
        .defaultSize(width: 1280, height: 820)
        #endif
    }

    private var root: some View {
        RootView()
            .environment(settings)
            .environment(library)
            .environment(AppServices.searchHistory)
            .preferredColorScheme(settings.appearance.colorScheme)
            .tint(settings.effectiveAccent)
    }
}

/// The navigation shell.
///
/// - iPhone: the system tab bar, one navigation stack per tab.
/// - iPad and Mac: **no sidebar**. A single top section bar in the navigation
///   bar's principal position, in the same glass language as the iPhone bar,
///   with one independent navigation stack per section. The Mac runs the iPad
///   layout in its own window instead of switching to a desktop source list.
struct RootView: View {
    enum Tab: String, CaseIterable, Hashable, Identifiable {
        case home, discover, search, library, settings

        var id: String { rawValue }

        var title: String {
            switch self {
            case .home: return "Home"
            case .discover: return "Discover"
            case .search: return "Search"
            case .library: return "Library"
            case .settings: return "Settings"
            }
        }

        var symbol: String {
            switch self {
            case .home: return "house.fill"
            case .discover: return "square.grid.2x2.fill"
            case .search: return "magnifyingglass"
            case .library: return "books.vertical.fill"
            case .settings: return "gearshape.fill"
            }
        }
    }

    @Environment(SettingsStore.self) private var settings
    @Environment(LibraryStore.self) private var library
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selection: Tab = .home
    @State private var paths: [Tab: NavigationPath] = [:]

    var body: some View {
        content
            .tint(settings.effectiveAccent)
            .aniDesktopWindowMinimum()
            .modifier(AniAppEnvironment(settings: settings))
            .task { applyConfiguration() }
            .onChange(of: settings.values) { _, _ in applyConfiguration() }
    }

    @ViewBuilder
    private var content: some View {
        if usesSectionBar {
            wideShell
        } else {
            phoneShell
        }
    }

    /// iPad regular width and every Mac window use the same shell. A Mac is
    /// always wide enough for the section bar, so it never falls back to a
    /// desktop-only sidebar.
    private var usesSectionBar: Bool {
        #if os(macOS)
        return true
        #else
        return sizeClass == .regular
        #endif
    }

    // MARK: - Shells

    /// iOS 26 keeps its native Liquid Glass tab bar. Earlier systems cannot
    /// float that bar without a material, so they hide the system bar and use
    /// the solid capsule fallback instead.
    @ViewBuilder
    private var phoneShell: some View {
        if #available(iOS 26.0, *) {
            phoneTabs(hidesSystemTabBar: false)
        } else {
            VStack(spacing: 0) {
                phoneTabs(hidesSystemTabBar: true)
                AniPhoneTabBarFallback(selection: $selection)
            }
            .background(AniBackground())
        }
    }

    private func phoneTabs(hidesSystemTabBar: Bool) -> some View {
        TabView(selection: $selection) {
            ForEach(Tab.allCases) { tab in
                stack(for: tab, showsSectionBar: false)
                    .aniPhoneTabBar(hidden: hidesSystemTabBar)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
    }

    /// iPad and Mac: one full-width stack, with the section bar living in the
    /// top navigation bar. No `NavigationSplitView` and no source list.
    private var wideShell: some View {
        ZStack {
            AniBackground()
            stack(for: selection, showsSectionBar: true)
        }
    }

    // MARK: - Stacks

    @ViewBuilder
    private func stack(for tab: Tab, showsSectionBar: Bool) -> some View {
        NavigationStack(path: path(for: tab)) {
            destination(tab)
                .background(AniBackground())
                .navigationTitle(tab.title)
                .aniInlineTitle()
                .toolbar {
                    if showsSectionBar {
                        ToolbarItem(placement: .principal) {
                            TopSectionBar(selection: $selection)
                        }
                    }
                }
                .navigationDestination(for: AnimeTitle.self) { title in
                    AnimeDetailsView(title: title, autoplay: false)
                }
        }
        .environment(\.aniUsesSectionBar, showsSectionBar)
    }

    private func path(for tab: Tab) -> Binding<NavigationPath> {
        Binding(
            get: { paths[tab] ?? NavigationPath() },
            set: { newValue in paths[tab] = newValue }
        )
    }

    @ViewBuilder
    private func destination(_ tab: Tab) -> some View {
        switch tab {
        case .home: HomeView()
        case .discover: DiscoverView()
        case .search: SearchView()
        case .library: LibraryView()
        case .settings: SettingsView()
        }
    }

    // MARK: - Configuration

    private func applyConfiguration() {
        AppServices.apply(settings)
        library.configure(settings: settings.values.privacy, storage: settings.values.storage)
        verifyDomainIfNeeded()
    }

    /// An optional launch check. It only ever moves between Ani.pm's own hosts,
    /// and only when the viewer enabled the check, so there is no silent switch
    /// to an unrelated domain.
    private func verifyDomainIfNeeded() {
        guard settings.values.domains.autoFallback else { return }
        guard settings.values.domains.domain != .custom else { return }
        let current = settings.activeHost
        Task {
            let result = await DomainProbe.probe(host: current, timeout: settings.values.network.connectionTimeout)
            guard !result.succeeded else { return }
            for candidate in DomainConfiguration.supported where candidate.host != current {
                let probe = await DomainProbe.probe(host: candidate.host,
                                                    timeout: settings.values.network.connectionTimeout)
                if probe.succeeded {
                    settings.values.domains.domain = DomainConfiguration.choice(for: candidate.host)
                    return
                }
            }
        }
    }
}

/// The top navigation bar shown on iPad and Mac. It is a glass capsule of the
/// same five destinations the iPhone uses, placed in the navigation bar's
/// principal position so it stays visible while content scrolls and never
/// covers it. In a narrow window the labels give way to icons instead of
/// clipping, and the pointer gets hover feedback and a help tooltip.
struct TopSectionBar: View {
    @Binding var selection: RootView.Tab
    @Environment(\.aniTheme) private var theme
    @Environment(SettingsStore.self) private var settings
    @State private var hovered: RootView.Tab?

    var body: some View {
        Group {
            if settings.values.appearance.showNavLabels {
                ViewThatFits(in: .horizontal) {
                    bar(showsLabels: true)
                    bar(showsLabels: false)
                }
            } else {
                bar(showsLabels: false)
            }
        }
        .padding(4)
        .aniGlass(radius: 24)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }

    private func bar(showsLabels: Bool) -> some View {
        HStack(spacing: 3) {
            ForEach(RootView.Tab.allCases) { tab in
                Button {
                    withAnimation(theme.reducedMotion ? nil : .snappy(duration: 0.2)) {
                        selection = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 13, weight: .semibold))
                        if showsLabels {
                            Text(tab.title)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(selection == tab ? Color.aniInk : Color.secondary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, settings.values.appearance.compactNavBar ? 5 : 7)
                    .background {
                        if selection == tab {
                            Capsule()
                                .fill(theme.accentColor.opacity(0.20))
                                .overlay {
                                    Capsule().strokeBorder(theme.accentColor.opacity(0.35), lineWidth: 0.6)
                                }
                        } else if hovered == tab {
                            Capsule().fill(Color.primary.opacity(0.06))
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Show \(tab.title)")
                .onHover { inside in
                    if inside {
                        hovered = tab
                    } else if hovered == tab {
                        hovered = nil
                    }
                }
                .accessibilityAddTraits(selection == tab ? [.isSelected, .isButton] : .isButton)
                .accessibilityLabel(tab.title)
            }
        }
    }
}

/// The iPhone 17/18 tab bar. It mirrors the five items and selected capsule of
/// the iOS 26 bar, but sits in a conventional solid capsule rather than Liquid
/// Glass. It occupies its own row, so page content is never covered.
struct AniPhoneTabBarFallback: View {
    @Binding var selection: RootView.Tab
    @Environment(\.aniTheme) private var theme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(RootView.Tab.allCases) { tab in
                Button {
                    withAnimation(theme.reducedMotion ? nil : .snappy(duration: 0.2)) {
                        selection = tab
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 19, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(selection == tab ? Color.aniInk : Color.primary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 7)
                    .background {
                        if selection == tab {
                            Capsule()
                                .fill(theme.accentColor.opacity(0.22))
                                .overlay {
                                    Capsule().strokeBorder(theme.accentColor.opacity(0.38),
                                                           lineWidth: 0.6)
                                }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == tab ? [.isSelected, .isButton] : .isButton)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: 500)
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background {
            Capsule(style: .continuous)
                .fill(Color.aniSurface)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.aniHairline.opacity(0.9), lineWidth: 0.7)
                }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }
}

/// Applies the viewer's accessibility and appearance overrides once, at the
/// root, so every screen inherits them.
struct AniAppEnvironment: ViewModifier {
    let settings: SettingsStore

    func body(content: Content) -> some View {
        content
            .aniTheme(AniTheme(settings.values))
            .toggleStyle(AniToggleStyle())
            .modifier(DynamicTypeOverride(size: settings.dynamicTypeOverride))
            .environment(\.legibilityWeight, settings.values.accessibility.boldText ? .bold : nil)
            .controlSize(settings.values.accessibility.largerTapTargets ? .large : .regular)
    }
}

/// Applies the viewer's Dynamic Type override only when they asked for one.
struct DynamicTypeOverride: ViewModifier {
    let size: DynamicTypeSize?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let size {
            content.dynamicTypeSize(size)
        } else {
            content
        }
    }
}
