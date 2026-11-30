import SwiftUI

struct AnimeDetailsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LibraryStore.self) private var library
    @Environment(\.aniTheme) private var theme

    @State private var model: AnimeDetailsViewModel
    @State private var playerContext: PlayerContext?
    @State private var synopsisExpanded = false
    @State private var didAutoplay = false

    private let autoplay: Bool

    init(title: AnimeTitle, autoplay: Bool = false) {
        _model = State(initialValue: AnimeDetailsViewModel(title: title))
        self.autoplay = autoplay
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                artwork

                VStack(alignment: .leading, spacing: 22) {
                    titleBlock
                    identity
                    actions
                    if let series = model.series {
                        facts(for: series)
                        synopsis(for: series.title)
                        genres(for: series.title)
                        episodes(for: series)
                    } else {
                        switch model.state {
                        case .loading:
                            StatusView(kind: .loading("Loading episodes"))
                        case .failed(let error):
                            StatusView(kind: .failure(error)) { Task { await model.load() } }
                        case .loaded:
                            EmptyView()
                        }
                    }
                }
                .padding(.horizontal, theme.gutter)
                .padding(.top, 18)
                .padding(.bottom, 44)
                .frame(maxWidth: AniMetrics.readableWidth, alignment: .leading)
                // Centre the readable column in a wide Mac window while keeping
                // its text left-aligned; on iPad the cap is close to full width.
                .frame(maxWidth: .infinity)
            }
        }
        .scrollIndicators(theme.showsScrollIndicators ? .visible : .hidden)
        .background(AniBackground())
        .navigationTitle(model.seed.title)
        .aniInlineTitle()
        .task {
            await model.load()
            tryAutoplay()
        }
        .onChange(of: model.series?.episodes.count) { _, _ in tryAutoplay() }
        .aniPlayerCover(item: $playerContext) { PlayerView(context: $0) }
    }

    // MARK: - Artwork

    private var artwork: some View {
        BannerImage(url: model.seed.bannerURL ?? model.seed.posterURL, maxHeight: 400)
            .overlay {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0.28),
                    .init(color: .black.opacity(0.55), location: 0.78),
                    .init(color: .black.opacity(0.86), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                PosterImage(url: model.seed.posterURL,
                            aspectRatio: theme.posterAspect,
                            cornerRadius: theme.cornerRadius,
                            showsBorder: true,
                            showsShadow: true)
                    .frame(width: 96)
                    .padding(.horizontal, theme.gutter)
                    .padding(.bottom, 16)
            }
    }

    // MARK: - Title + identity + actions

    /// The title is deliberately below the hero rather than sharing the poster’s
    /// overlay: long titles then wrap in the readable column instead of growing
    /// upwards over the artwork.
    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.seed.title)
                .font(.system(.title2, design: .default, weight: .heavy))
                .foregroundStyle(Color.aniInk)
                .fixedSize(horizontal: false, vertical: true)

            if let native = model.seed.nativeTitle, !native.isEmpty, native != model.seed.title {
                Text(native)
                    .font(AniType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private var identity: some View {
        // Chips wrap instead of squeezing or running off narrow phones.
        FlowRow(spacing: 8) {
            if let score = model.seed.score {
                MetaChip(text: String(format: "%.\(theme.scoreDecimals)f", score), highlighted: true)
            }
            if let year = model.seed.year { MetaChip(text: String(year)) }
            if let format = model.seed.format { MetaChip(text: format) }
            if let status = model.seed.status { MetaChip(text: status) }
            if let total = model.seed.episodes?.bestTotal { MetaChip(text: "\(total) episodes") }
            if let rating = model.seed.rating { MetaChip(text: rating) }
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button {
                playFirst()
            } label: {
                Label(resumeTitle, systemImage: "play.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.aniOnAccent)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 11)
                    .background(theme.accentColor, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(model.firstPlayableEpisode == nil)
            .opacity(model.firstPlayableEpisode == nil ? 0.45 : 1)
            .accessibilityLabel(model.firstPlayableEpisode == nil ? "No playable episode" : resumeTitle)

            Button {
                withAnimation(theme.reducedMotion ? nil : .snappy(duration: 0.2)) {
                    _ = library.toggleFavorite(model.seed)
                }
            } label: {
                Image(systemName: library.isFavorite(model.seed.anilistId) ? "heart.fill" : "heart")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(library.isFavorite(model.seed.anilistId) ? theme.accentColor : Color.aniInk)
                    .frame(width: 44, height: 44)
                    .background(Color.aniSurface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(library.isFavorite(model.seed.anilistId) ? "Remove from favourites" : "Add to favourites")

            if let site = model.seed.siteURL {
                Link(destination: site) {
                    Image(systemName: "safari")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.aniInk)
                        .frame(width: 44, height: 44)
                        .background(Color.aniSurface, in: Circle())
                }
                .accessibilityLabel("Open on \(settings.activeHost)")
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - Facts

    private func facts(for series: AnimeSeries) -> some View {
        let items: [(String, String)] = [
            ("Episodes", "\(series.episodes.count)"),
            ("Format", model.seed.format ?? "—"),
            ("Status", model.seed.status ?? "—"),
            ("Year", model.seed.year.map(String.init) ?? "—"),
            ("Studio", series.title.studios.first ?? "—"),
            ("Audio", audioSummary(series))
        ]

        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10)], spacing: 10) {
            ForEach(items, id: \.0) { item in
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.0.uppercased())
                        .font(AniType.eyebrow)
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text(item.1)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.aniInk)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.aniSurface, in: theme.shape(12))
            }
        }
    }

    /// Reads the real availability flags instead of asserting a fixed pair.
    private func audioSummary(_ series: AnimeSeries) -> String {
        var sub = false, dub = false, hard = false
        for episode in series.episodes {
            sub = sub || episode.available.sub || episode.available.subHard
            dub = dub || episode.available.dub || episode.available.dubHard
            hard = hard || episode.available.subHard || episode.available.dubHard
        }
        var parts: [String] = []
        if sub { parts.append("Sub") }
        if dub { parts.append("Dub") }
        if hard { parts.append("Hard") }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    // MARK: - Copy

    private func synopsis(for title: AnimeTitle) -> some View {
        Group {
            if let synopsis = title.synopsis, !synopsis.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("About")
                        .font(AniType.headline)
                        .foregroundStyle(Color.aniInk)
                    Text(synopsis)
                        .font(AniType.body)
                        .foregroundStyle(.secondary)
                        .lineSpacing(3)
                        .lineLimit(synopsisExpanded ? nil : 5)
                    Button(synopsisExpanded ? "Show less" : "Read more") {
                        withAnimation(theme.reducedMotion ? nil : .snappy(duration: 0.25)) {
                            synopsisExpanded.toggle()
                        }
                    }
                    .font(AniType.label)
                    .foregroundStyle(Color.aniInk)
                }
            }
        }
    }

    private func genres(for title: AnimeTitle) -> some View {
        Group {
            if !title.genres.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(title.genres, id: \.self) { genre in
                            MetaChip(text: genre)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    // MARK: - Episodes

    private func episodes(for series: AnimeSeries) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Episodes",
                          subtitle: "\(series.episodes.count) listed by Ani.pm",
                          trailing: watchedSummary(series))

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 60, maximum: 78), spacing: 10)],
                      alignment: .leading,
                      spacing: 10) {
                ForEach(series.episodes) { episode in
                    Button {
                        playerContext = PlayerContext(series: series, episode: episode)
                    } label: {
                        EpisodeCell(episode: episode,
                                    watched: library.history.contains {
                                        $0.anilistId == series.title.anilistId && $0.episode == episode.number
                                    })
                    }
                    .buttonStyle(.plain)
                    .disabled(PlaybackPlan.isUnavailable(episode))
                    .accessibilityLabel("Episode \(episode.number), \(availabilityLabel(episode))")
                }
            }
        }
    }

    private func watchedSummary(_ series: AnimeSeries) -> String? {
        let count = library.history.filter { $0.anilistId == series.title.anilistId }.count
        return count > 0 ? "\(count) started" : nil
    }

    // MARK: - Helpers

    private var resumeTitle: String {
        guard let episode = model.firstPlayableEpisode else { return "Play" }
        if settings.values.playback.resumeEnabled,
           library.resumePosition(anilistId: model.seed.anilistId, episode: episode.number) != nil {
            return "Resume ep \(episode.number)"
        }
        return "Play ep \(episode.number)"
    }

    private func availabilityLabel(_ episode: AnimeEpisode) -> String {
        var parts: [String] = []
        if episode.available.sub { parts.append("subtitled") }
        if episode.available.dub { parts.append("dubbed") }
        if episode.available.subHard || episode.available.dubHard { parts.append("burned-in subtitles") }
        return parts.isEmpty ? "unavailable" : parts.joined(separator: ", ")
    }

    private func playFirst() {
        guard let series = model.series, let episode = model.firstPlayableEpisode else { return }
        playerContext = PlayerContext(series: series, episode: episode)
    }

    private func tryAutoplay() {
        guard autoplay, !didAutoplay,
              let series = model.series,
              let episode = model.firstPlayableEpisode else { return }
        didAutoplay = true
        playerContext = PlayerContext(series: series, episode: episode)
    }
}

/// One episode button: number, audio dots and a watched marker.
private struct EpisodeCell: View {
    let episode: AnimeEpisode
    let watched: Bool

    @Environment(\.aniTheme) private var theme

    var body: some View {
        VStack(spacing: 5) {
            Text("\(episode.number)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PlaybackPlan.isUnavailable(episode) ? Color.secondary : Color.aniInk)

            HStack(spacing: 3) {
                if episode.available.sub { Text("SUB") }
                if episode.available.dub { Text("DUB") }
                if !episode.available.sub && !episode.available.dub { Text("—") }
            }
            .font(.system(size: 8, weight: .bold, design: .rounded))
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(Color.aniSurface, in: theme.shape(10))
        .overlay {
            theme.shape(10)
                .strokeBorder(watched ? theme.accentColor : Color.aniHairline,
                              lineWidth: watched ? 1.5 : 0.5)
        }
        .opacity(PlaybackPlan.isUnavailable(episode) ? 0.4 : 1)
        .accessibilityElement(children: .ignore)
    }
}

extension AnimeEpisode {
    static let placeholder = AnimeEpisode(number: 0,
                                          title: nil,
                                          runtimeSeconds: nil,
                                          aired: nil,
                                          thumbnail: nil,
                                          available: .init(),
                                          embed: nil)
}
