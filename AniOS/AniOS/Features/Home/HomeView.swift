import SwiftUI

struct HomeView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LibraryStore.self) private var library
    @Environment(\.aniTheme) private var theme

    @State private var model = HomeViewModel()
    @State private var heroTarget: AnimeTitle?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: theme.sectionSpacing) {
                switch model.state {
                case .loading:
                    loadingSkeleton
                case .failed(let error):
                    StatusView(kind: .failure(error)) {
                        Task { await load(refresh: true) }
                    }
                    .padding(.top, 48)
                case .loaded(let feeds):
                    content(feeds)
                }
            }
            .padding(.bottom, 36)
        }
        // Only a full-bleed banner may run under the status bar and navigation
        // title. Loading rows, compact heroes and a hidden hero must start
        // below the navigation bar instead of colliding with it.
        .ignoresSafeArea(edges: usesBleedHero ? .top : [])
        .scrollIndicators(theme.showsScrollIndicators ? .visible : .hidden)
        .refreshable { await load(refresh: true) }
        .task { await load(refresh: false) }
        .navigationDestination(item: $heroTarget) { title in
            AnimeDetailsView(title: title, autoplay: true)
        }
    }

    // MARK: - Composition

    @ViewBuilder
    private func content(_ feeds: HomeFeeds) -> some View {
        ForEach(sections(for: feeds), id: \.self) { section in
            switch section {
            case .hero: hero(feeds)
            case .continueWatching: continueWatching
            case .trending: trending(feeds)
            case .popular: popular(feeds)
            case .recent: recent(feeds)
            case .airing: airing(feeds)
            }
        }
    }

    private enum Section: Hashable {
        case hero, continueWatching, trending, popular, recent, airing
    }

    /// Section order follows the viewer's choice; visibility follows their
    /// switches. Empty sections are hidden unless they asked to see them.
    private func sections(for feeds: HomeFeeds) -> [Section] {
        let prefs = settings.values.home
        var ordered: [Section]
        switch prefs.order {
        case .editorial:
            ordered = [.hero, .continueWatching, .trending, .popular, .recent, .airing]
        case .discovery:
            ordered = [.hero, .recent, .trending, .popular, .airing, .continueWatching]
        case .library:
            ordered = [.continueWatching, .hero, .airing, .trending, .popular, .recent]
        }

        return ordered.filter { section in
            switch section {
            case .hero:
                return prefs.showHero && (!feeds.trending.isEmpty || !feeds.popular.isEmpty)
            case .continueWatching:
                return prefs.showContinueWatching && (!library.continueWatching.isEmpty || prefs.showEmptySections)
            case .trending:
                return prefs.showTrending && (!feeds.trending.isEmpty || prefs.showEmptySections)
            case .popular:
                return prefs.showPopular && (!feeds.popular.isEmpty || prefs.showEmptySections)
            case .recent:
                return prefs.showRecentlyUpdated && (!feeds.recentlyUpdated.isEmpty || prefs.showEmptySections)
            case .airing:
                return prefs.showAiring && (!airingRows(feeds).isEmpty || prefs.showEmptySections)
            }
        }
    }

    // MARK: - Hero

    private var usesBleedHero: Bool {
        guard theme.heroStyle == .banner,
              settings.values.home.showHero,
              case .loaded(let feeds) = model.state else { return false }
        return heroTitle(in: feeds) != nil
    }

    private func heroTitle(in feeds: HomeFeeds) -> AnimeTitle? {
        switch settings.values.home.heroSource {
        case .trending: return feeds.trending.first
        case .popular: return feeds.popular.first
        case .recent:
            guard let episode = feeds.recentlyUpdated.first else { return nil }
            return recentTitle(episode)
        }
    }

    @ViewBuilder
    private func hero(_ feeds: HomeFeeds) -> some View {
        if let title = heroTitle(in: feeds) {
            HeroFeature(title: title,
                        onPlay: { heroTarget = title },
                        onOpen: { heroTarget = title })
        }
    }

    // MARK: - Rails

    @ViewBuilder
    private var continueWatching: some View {
        let entries = Array(library.continueWatching.prefix(settings.values.home.continueCount))
        RailSection(title: "Continue watching",
                    subtitle: "Pick up where you stopped",
                    trailing: entries.isEmpty ? nil : "\(entries.count)") {
            if entries.isEmpty {
                emptyRail("Nothing in progress yet")
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: theme.railSpacing) {
                        ForEach(entries) { entry in
                            NavigationLink(value: title(from: entry)) {
                                ContinueCard(entry: entry,
                                             showsProgress: settings.values.home.showContinueProgress,
                                             showsPercent: settings.values.accessibility.differentiateWithoutColor)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, theme.gutter)
                }
                .scrollIndicators(theme.showsScrollIndicators ? .visible : .hidden)
            }
        }
    }

    @ViewBuilder
    private func trending(_ feeds: HomeFeeds) -> some View {
        titleSection(Array(feeds.trending.prefix(settings.values.home.trendingCount)),
                     title: "Trending",
                     subtitle: "What Ani.pm is watching this week",
                     empty: "No trending titles right now")
    }

    @ViewBuilder
    private func popular(_ feeds: HomeFeeds) -> some View {
        titleSection(Array(feeds.popular.prefix(settings.values.home.popularCount)),
                     title: "Popular",
                     subtitle: "All-time favourites",
                     empty: "No popular titles right now")
    }

    /// Rails by default; a plain grid when the viewer prefers one.
    @ViewBuilder
    private func titleSection(_ titles: [AnimeTitle],
                              title: String,
                              subtitle: String,
                              empty: String) -> some View {
        if settings.values.home.useRails {
            RailSection(title: title,
                        subtitle: subtitle,
                        trailing: "\(titles.count)") {
                if titles.isEmpty {
                    emptyRail(empty)
                } else {
                    posterRail(titles)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: title, subtitle: subtitle, trailing: "\(titles.count)")
                if titles.isEmpty {
                    emptyRail(empty)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 108, maximum: theme.gridMaxWidth),
                                                 spacing: theme.railSpacing)],
                              alignment: .leading,
                              spacing: 16) {
                        ForEach(titles) { title in
                            NavigationLink(value: title) {
                                AnimeCard(title: title, showsViewsBadge: settings.values.home.showViews)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, theme.gutter)
        }
    }

    @ViewBuilder
    private func recent(_ feeds: HomeFeeds) -> some View {
        let rows = Array(feeds.recentlyUpdated.prefix(settings.values.home.recentCount))
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Recently updated", subtitle: "Newest episodes on Ani.pm")
                .padding(.horizontal, theme.gutter)

            if rows.isEmpty {
                emptyRail("No new episodes yet")
            } else if theme.compactRows || settings.values.home.recentCount <= 4 {
                VStack(spacing: 8) {
                    ForEach(rows) { episode in
                        NavigationLink(value: recentTitle(episode)) {
                            MediaRow(title: episode.title,
                                     subtitle: "Episode \(episode.episode) · \(episode.availabilityLabel)",
                                     poster: episode.posterURL,
                                     trailing: trailingLabel(episode))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, theme.gutter)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 12)], spacing: 12) {
                    ForEach(rows) { episode in
                        NavigationLink(value: recentTitle(episode)) {
                            MediaRow(title: episode.title,
                                     subtitle: "Episode \(episode.episode) · \(episode.availabilityLabel)",
                                     poster: episode.posterURL,
                                     trailing: trailingLabel(episode))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, theme.gutter)
            }
        }
    }

    @ViewBuilder
    private func airing(_ feeds: HomeFeeds) -> some View {
        let entries = Array(airingRows(feeds).prefix(settings.values.home.airingCount))
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Airing this week", subtitle: "Already playable on Ani.pm")
                .padding(.horizontal, theme.gutter)

            if entries.isEmpty {
                emptyRail("Nothing scheduled in this window")
            } else {
                VStack(spacing: 0) {
                    ForEach(entries) { entry in
                        HStack(spacing: 12) {
                            Text(entry.kind.uppercased())
                                .font(AniType.eyebrow)
                                .foregroundStyle(Color.aniOnAccent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(theme.accentColor, in: Capsule())

                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.aniInk)
                                    .lineLimit(1)
                                Text("Episode \(entry.episode)")
                                    .font(AniType.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 8)

                            Text(entry.airDate?.formatted(.dateTime.weekday(.abbreviated).hour().minute()) ?? "—")
                                .font(AniType.mono)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, theme.compactRows ? 7 : 10)

                        if entry.id != entries.last?.id, theme.showsDividers {
                            Divider().overlay(Color.aniHairline.opacity(theme.hairlineOpacity))
                        }
                    }
                }
                .padding(.horizontal, theme.gutter)
                .padding(.vertical, 4)
                .background(Color.aniSurface, in: theme.shape(16))
                .overlay {
                    theme.shape(16).strokeBorder(Color.aniHairline.opacity(theme.hairlineOpacity), lineWidth: 0.5)
                }
                .padding(.horizontal, theme.gutter)
            }
        }
    }

    private func airingRows(_ feeds: HomeFeeds) -> [ScheduleEntry] {
        let horizon = Calendar.current.date(byAdding: .day,
                                            value: settings.values.home.airingDaysAhead,
                                            to: .now) ?? .now
        return feeds.airingThisWeek.filter { entry in
            guard let date = entry.airDate else { return false }
            return date <= horizon
        }
    }

    // MARK: - Pieces

    private func posterRail(_ titles: [AnimeTitle]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: theme.railSpacing) {
                ForEach(titles) { title in
                    NavigationLink(value: title) {
                        AnimeCard(title: title,
                                  width: AniMetrics.cardWidth * theme.density.scale,
                                  showsViewsBadge: settings.values.home.showViews)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, theme.gutter)
        }
        .scrollIndicators(theme.showsScrollIndicators ? .visible : .hidden)
        .task(id: titles.map(\.anilistId)) {
            guard settings.values.network.prefetch, !settings.values.network.lowDataMode else { return }
            await PosterLoader.shared.prefetch(titles.compactMap(\.posterURL),
                                               limit: settings.values.network.prefetchAhead)
        }
    }

    private func emptyRail(_ message: String) -> some View {
        Text(message)
            .font(AniType.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, theme.gutter)
            .padding(.vertical, 10)
    }

    private func trailingLabel(_ episode: RecentEpisode) -> String? {
        guard settings.values.home.showTimestamps else { return nil }
        return episode.addedDate.map { $0.formatted(.relative(presentation: .named)) }
    }

    private var loadingSkeleton: some View {
        VStack(alignment: .leading, spacing: 20) {
            RoundedRectangle(cornerRadius: 0, style: .continuous)
                .fill(Color.aniSurfaceRaised)
                .aspectRatio(AniMetrics.heroAspect, contentMode: .fit)
            HStack(spacing: theme.railSpacing) {
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                        .fill(Color.aniSurfaceRaised)
                        .frame(width: AniMetrics.cardWidth)
                        .aspectRatio(theme.posterAspect, contentMode: .fit)
                }
            }
            .padding(.horizontal, theme.gutter)
        }
        .redacted(reason: .placeholder)
        .accessibilityLabel("Loading Ani.pm")
    }

    private func recentTitle(_ episode: RecentEpisode) -> AnimeTitle {
        AnimeTitle(anilistId: episode.anilistId,
                   malId: nil,
                   title: episode.title,
                   nativeTitle: nil,
                   format: nil,
                   status: nil,
                   year: nil,
                   season: nil,
                   score: nil,
                   rating: nil,
                   durationMinutes: nil,
                   episodes: nil,
                   genres: [],
                   studios: [],
                   adult: episode.adult,
                   synopsis: nil,
                   poster: episode.poster,
                   banner: nil,
                   url: nil,
                   embed: episode.embed,
                   views: nil)
    }

    private func title(from entry: HistoryEntry) -> AnimeTitle {
        AnimeTitle(anilistId: entry.anilistId,
                   malId: nil,
                   title: entry.title,
                   nativeTitle: nil,
                   format: nil,
                   status: nil,
                   year: nil,
                   season: nil,
                   score: nil,
                   rating: nil,
                   durationMinutes: nil,
                   episodes: nil,
                   genres: [],
                   studios: [],
                   adult: false,
                   synopsis: nil,
                   poster: entry.poster,
                   banner: nil,
                   url: nil,
                   embed: nil,
                   views: nil)
    }

    private func load(refresh: Bool) async {
        let prefs = settings.values.home
        if !refresh, !prefs.refreshOnAppear, case .loaded = model.state { return }
        await model.load(includeAdult: settings.allowsAdultDiscovery, refresh: refresh)
    }
}

private struct ContinueCard: View {
    let entry: HistoryEntry
    var showsProgress = true
    var showsPercent = false

    @Environment(\.aniTheme) private var theme
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PosterImage(url: entry.posterURL,
                        aspectRatio: theme.posterAspect,
                        cornerRadius: theme.cornerRadius,
                        showsBorder: theme.showsPosterBorder,
                        showsShadow: theme.showsPosterShadow)
                .frame(width: 116 * theme.density.scale)
                .overlay(alignment: .bottom) {
                    if showsProgress {
                        ProgressBar(value: entry.progress)
                            .padding(.horizontal, 7)
                            .padding(.bottom, 7)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if showsPercent {
                        Text("\(Int(entry.progress * 100))%")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.45), in: Capsule())
                            .padding(6)
                    }
                }
                .modifier(HistoryBlur(enabled: settings.values.privacy.blurHistoryPosters))

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.aniInk)
                    .lineLimit(2)
                Text("Episode \(entry.episode)")
                    .font(AniType.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 116 * theme.density.scale)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.title), episode \(entry.episode), \(Int(entry.progress * 100)) percent watched")
    }
}

/// Privacy: an optional blur over posters in "Continue watching" so a shared
/// screen does not reveal what is being watched.
struct HistoryBlur: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        content.blur(radius: enabled ? 14 : 0)
    }
}
