import SwiftUI

struct PlayerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SettingsStore.self) private var settings
    @Environment(LibraryStore.self) private var library
    @Environment(\.aniTheme) private var theme

    private let context: PlayerContext
    @State private var model: PlayerViewModel
    @State private var bridge = PlayerBridge()
    @State private var blocked: BlockedNavigation?
    @State private var scrubValue: Double?
    @State private var confirmClose = false

    private struct BlockedNavigation: Identifiable {
        let id = UUID()
        let url: URL
        let reason: PlayerNavigationReason
    }

    init(context: PlayerContext) {
        self.context = context
        _model = State(initialValue: PlayerViewModel(context: context))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()

            if settings.values.playback.ambientGlow {
                RadialGradient(colors: [theme.accentColor.opacity(0.28), .clear],
                               center: .center,
                               startRadius: 20,
                               endRadius: 620)
                    .ignoresSafeArea()
                    .blur(radius: 30)
                    .allowsHitTesting(false)
            }

            // One full-bleed stage in every orientation. The previous portrait
            // layout stacked a 16:9 frame under a top bar with a `Spacer`
            // beneath it, which is what produced the large empty band.
            videoSurface
                .ignoresSafeArea()
                .simultaneousGesture(doubleTapSeekGesture)

            if model.showsNativeControls {
                nativeOverlay
            } else {
                embeddedOverlay
            }
        }
        .aniImmersiveChrome()
        .task {
            configure()
            model.start()
        }
        .onDisappear {
            model.flushProgress()
            AniPlatform.setScreenAwake(false)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active, settings.values.playback.pauseOnBackground {
                model.send("pause")
            }
        }
        .onChange(of: model.phase) { _, newPhase in
            guard newPhase == .playing, settings.values.accessibility.announcePlayback else { return }
            AniPlatform.announce("Playing \(model.series.title.title), episode \(model.episode.number)")
        }
        .onChange(of: model.isTheater) { _, value in
            if settings.values.playback.rememberTheater {
                settings.values.playback.theaterOnOpen = value
            }
        }
        .onChange(of: model.playbackRate) { _, value in
            if settings.values.playback.rememberSpeed {
                settings.values.playback.playbackRate = value
            }
        }
        .confirmationDialog("Close the player?",
                            isPresented: $confirmClose,
                            titleVisibility: .visible) {
            Button("Close", role: .destructive) { finishClose() }
            Button("Keep watching", role: .cancel) {}
        }
        .onChange(of: model.phase) { _, newPhase in
            guard newPhase == .ended, settings.values.playback.autoplayNext else { return }
            guard model.hasNextEpisode else { return }
            let delay = settings.values.playback.episodeAdvanceDelay
            Task {
                if delay > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                }
                guard !Task.isCancelled, model.phase == .ended else { return }
                model.playNextEpisode()
            }
        }
        .alert(alertTitle, isPresented: Binding(
            get: { blocked != nil },
            set: { if !$0 { blocked = nil } }
        )) {
            Button("Open") {
                if let url = blocked?.url { AniPlatform.openExternal(url) }
                blocked = nil
            }
            Button("Not now", role: .cancel) { blocked = nil }
        } message: {
            Text(alertMessage)
        }
    }

    // MARK: - Stage

    @ViewBuilder
    private var videoSurface: some View {
        if let html = model.html {
            EmbedWebView(html: html,
                         reloadToken: model.reloadToken,
                         bridge: bridge,
                         origin: model.embedOrigin,
                         allowedHosts: model.allowedFrameHosts,
                         isInteractive: model.controlsMode == .embedded,
                         onEvent: { model.handle($0) },
                         onBlockedNavigation: handleBlocked)
        } else {
            Color.black
        }
    }

    /// Ani.pm Player Controls: the embed owns the screen and every control in
    /// it. AniOS only floats a way out, so nothing is shown twice.
    private var embeddedOverlay: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                if model.isMuted {
                    unmuteButton
                }
                Spacer()
                closeButton
            }
            Spacer(minLength: 0)
            if case let .failed(failure) = model.phase {
                failurePanel(failure)
            }
            if let message = model.statusMessage {
                statusChip(message)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .ignoresSafeArea(edges: .bottom)
    }

    private var nativeOverlay: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 0)
            if model.isMuted {
                unmuteButton
                    .padding(.bottom, 10)
            }
            if case let .failed(failure) = model.phase {
                failurePanel(failure)
                    .padding(.bottom, 14)
            }
            controlBar
        }
    }

    // MARK: - Chrome

    private var topBar: some View {
        HStack(alignment: .top, spacing: 12) {
            closeButton

            VStack(alignment: .leading, spacing: 2) {
                Text(settings.values.playback.showEpisodeTitle
                     ? model.series.title.title
                     : "Now playing")
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text("Episode \(model.episode.number)")
                    if settings.values.playback.showEpisodeTitle,
                       let title = model.episode.title, !title.isEmpty {
                        Text("· \(title)").lineLimit(1)
                    }
                    if let source = model.currentSource {
                        Text("· \(source.displayName)")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
            }
            .foregroundStyle(.white)

            Spacer()

            if let message = model.statusMessage {
                statusChip(message)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 24)
        .background(
            LinearGradient(colors: [.black.opacity(0.72), .clear],
                           startPoint: .top,
                           endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        )
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel("Close player")
        .accessibilityIdentifier("player.close")
    }

    private var unmuteButton: some View {
        Button {
            model.toggleMute()
        } label: {
            Label("Sound off · Unmute", systemImage: "speaker.slash.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("player.unmute")
    }

    private func statusChip(_ message: String) -> some View {
        Text(message)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
    }

    // MARK: - Native controls

    private var controlBar: some View {
        VStack(spacing: settings.values.playback.dimControls ? 4 : 8) {
            if settings.values.playback.showBufferIndicator, model.isBuffering {
                ProgressView()
                    .tint(theme.accentColor)
                    .scaleEffect(0.8)
            }

            scrubber

            HStack(spacing: 20) {
                Button { model.playPreviousEpisode() } label: {
                    Image(systemName: "backward.end.fill")
                }
                .disabled(!model.hasPreviousEpisode)
                .accessibilityLabel("Previous episode")
                .accessibilityIdentifier("player.previous")

                Button { model.seekBy(-Double(settings.values.playback.seekStep)) } label: {
                    Image(systemName: "gobackward.\(settings.values.playback.seekStep)")
                }
                .accessibilityLabel("Back \(settings.values.playback.seekStep) seconds")
                .accessibilityIdentifier("player.back")

                Button {
                    model.send(model.isPaused ? "play" : "pause")
                } label: {
                    Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: settings.values.accessibility.largePlayerControls ? 27 : 22))
                        .frame(minWidth: 44, minHeight: 44)
                }
                .modifier(PlayPauseShortcut(enabled: settings.values.accessibility.keyboardShortcuts))
                .accessibilityLabel(model.isPaused ? "Play" : "Pause")
                .accessibilityIdentifier("player.toggle")

                Button { model.seekBy(Double(settings.values.playback.seekStep)) } label: {
                    Image(systemName: "goforward.\(settings.values.playback.seekStep)")
                }
                .accessibilityLabel("Forward \(settings.values.playback.seekStep) seconds")
                .accessibilityIdentifier("player.forward")

                Button { model.playNextEpisode() } label: {
                    Image(systemName: "forward.end.fill")
                }
                .disabled(!model.hasNextEpisode)
                .accessibilityLabel("Next episode")
                .accessibilityIdentifier("player.next")

                Spacer(minLength: 0)

                Text(timeLabel)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.75))
                    .accessibilityIdentifier("player.time")
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.vertical, 6)

            utilityRow

            if settings.values.playback.showDiagnostics {
                Text(playbackDiagnostics)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("player.diagnostics")
            }
        }
        .opacity(settings.values.playback.dimControls ? 0.82 : 1)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(
            LinearGradient(colors: [.clear, .black.opacity(0.9)],
                           startPoint: .top,
                           endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private var scrubber: some View {
        Slider(
            value: Binding(
                get: { scrubValue ?? model.position },
                set: { scrubValue = $0 }
            ),
            in: 0...max(model.duration, 1),
            onEditingChanged: { editing in
                if !editing, let value = scrubValue {
                    model.seek(to: value)
                    scrubValue = nil
                }
            }
        )
        .tint(theme.accentColor)
        .disabled(model.duration <= 0)
        .accessibilityLabel("Playback position")
        .accessibilityValue("\(timeLabel(model.position)) of \(timeLabel(model.duration))")
    }

    private var utilityRow: some View {
        HStack(spacing: 14) {
            if settings.values.playback.showSourceMenu, model.sources.count >= 1 {
                Menu {
                    ForEach(model.sources) { source in
                        Button {
                            model.switchTo(source)
                        } label: {
                            Label(source.displayName,
                                  systemImage: source == model.currentSource ? "checkmark" : "")
                        }
                    }
                    Divider()
                    Button { model.retry() } label: {
                        Label("Retry playback", systemImage: "arrow.clockwise")
                    }
                } label: {
                    Label(model.currentSource?.shortName ?? "SOURCE", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                }
                .accessibilityLabel("Playback source and retry")
                .accessibilityIdentifier("player.sources")
            }

            if settings.values.playback.showQualityMenu, !model.qualities.isEmpty {
                Menu {
                    Button("Auto") { model.setQuality(0) }
                    ForEach(model.qualities, id: \.self) { height in
                        Button("\(height)p") { model.setQuality(height) }
                    }
                } label: {
                    Text(model.qualityHeight.map { "\($0)p" } ?? "Auto")
                        .font(.caption.weight(.semibold))
                }
                .accessibilityLabel("Quality")
            }

            if settings.values.playback.showSubtitleMenu, !model.subtitleTracks.isEmpty {
                Menu {
                    Button("Off") { model.setSubtitle(nil) }
                    ForEach(model.subtitleTracks, id: \.self) { track in
                        Button(track) { model.setSubtitle(track) }
                    }
                } label: {
                    Image(systemName: model.subtitleLabel == nil ? "captions.bubble" : "captions.bubble.fill")
                        .font(.caption.weight(.semibold))
                }
                .accessibilityLabel("Subtitles")
            }

            if settings.values.playback.showSpeedMenu {
                Menu {
                    ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                        Button(String(format: "%.2g×", rate)) { model.setPlaybackRate(rate) }
                    }
                } label: {
                    Text(String(format: "%.2g×", model.playbackRate))
                        .font(.caption.weight(.semibold))
                }
                .accessibilityLabel("Playback speed")
            }

            if settings.values.playback.showMuteButton {
                Button { model.toggleMute() } label: {
                    Image(systemName: model.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.caption.weight(.semibold))
                }
                .accessibilityLabel(model.isMuted ? "Unmute player" : "Mute player")
                .accessibilityIdentifier("player.mute")
            }

            Spacer(minLength: 0)

            if settings.values.playback.showTheaterButton {
                Button { model.toggleTheater() } label: {
                    Image(systemName: model.isTheater ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
                        .font(.caption.weight(.semibold))
                }
                .accessibilityLabel(model.isTheater ? "Leave theater mode" : "Theater mode")
            }

            if model.awaitingPress {
                Button {
                    model.send("play")
                } label: {
                    Label("Start", systemImage: "play.fill")
                        .font(.caption.weight(.semibold))
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.bottom, 6)
    }

    // MARK: - Failure

    private func failurePanel(_ failure: PlayerViewModel.PlaybackFailure) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(.orange)
            Text("Playback stopped")
                .font(.headline)
            Text(failure.message)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                if failure.canRetry {
                    Button("Try Again") { model.retry() }
                        .buttonStyle(.borderedProminent)
                }
                if model.sources.count > 1 {
                    Menu("Switch Source") {
                        ForEach(model.sources) { source in
                            Button(source.displayName) { model.switchTo(source) }
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.horizontal, 28)
        .foregroundStyle(.white)
    }

    // MARK: - Actions

    private func configure() {
        let playback = settings.values.playback
        model.apply(PlaybackPreferences(
            preferredAudio: playback.audio,
            preferHardsub: playback.preferHardsub,
            automaticFallback: playback.automaticFallback,
            autoplayNext: playback.autoplayNext,
            includeAdult: !settings.values.privacy.hideAdultEverywhere,
            startAt: resumeStart(),
            controlsMode: playback.controlsMode,
            host: settings.activeHost,
            autoplay: playback.autoplayOnOpen,
            autoSkip: playback.autoSkipIntros,
            theater: playback.theaterOnOpen,
            subtitles: playback.subtitles.embedValue,
            accentHex: playback.accent.hex(custom: playback.customAccentHex),
            startMuted: playback.startMuted,
            autoUnmute: playback.autoUnmute,
            quality: playback.quality.rawValue,
            playbackRate: playback.playbackRate,
            showEpisodeBrowser: playback.showEpisodeBrowser,
            inPlaceEpisodeChange: playback.inPlaceEpisodeChange,
            seekStep: playback.seekStep,
            readyTimeout: playback.readyTimeout,
            progressInterval: playback.progressInterval,
            ambientGlow: playback.ambientGlow,
            qualityFallback: playback.qualityFallback
        ))
        model.commandSink = bridge

        model.onProgress = { position, duration in
            guard settings.values.privacy.saveHistory else { return }
            library.record(title: model.series.title,
                           episode: model.episode,
                           position: position,
                           duration: duration,
                           language: model.currentSource?.language ?? settings.values.playback.audio)
        }
        model.onMutePreference = { muted in
            guard settings.values.playback.rememberMute else { return }
            settings.values.playback.startMuted = muted
        }

        AniPlatform.setScreenAwake(settings.values.playback.keepScreenAwake)
    }

    private func resumeStart() -> Int? {
        let playback = settings.values.playback
        guard playback.resumeEnabled else { return nil }
        guard let resume = library.resumePosition(anilistId: model.series.title.anilistId,
                                                  episode: model.episode.number) else { return nil }
        guard resume.position >= Double(playback.resumeThreshold) else { return nil }
        if playback.startOverOnRewatch, resume.duration > 0,
           resume.position / resume.duration >= 0.9 {
            return nil
        }
        return Int(resume.position)
    }

    private func close() {
        if settings.values.playback.confirmBeforeClosing {
            confirmClose = true
            return
        }
        finishClose()
    }

    private func finishClose() {
        model.flushProgress()
        if settings.values.playback.closeAction == .nextEpisode, model.hasNextEpisode {
            model.playNextEpisode()
        } else {
            dismiss()
        }
    }

    /// Double-tap seeks only in AniOS Controls mode, where the frame does not
    /// need its own touches. In Ani.pm mode the embed owns every tap.
    private var doubleTapSeekGesture: some Gesture {
        SpatialTapGesture(count: 2)
            .onEnded { value in
                guard settings.values.playback.doubleTapSeek,
                      model.controlsMode == .native else { return }
                let step = Double(settings.values.playback.seekStep)
                if value.location.x < 120 {
                    model.seekBy(-step)
                } else {
                    model.seekBy(step)
                }
            }
    }

    private struct PlayPauseShortcut: ViewModifier {
        let enabled: Bool

        @ViewBuilder
        func body(content: Content) -> some View {
            if enabled {
                content.keyboardShortcut(.space, modifiers: [])
            } else {
                content
            }
        }
    }

    private var playbackDiagnostics: String {
        var parts = ["phase \(model.phase)", "source \(model.currentSource?.shortName ?? "—")"]
        parts.append("quality \(model.qualityHeight.map { "\($0)p" } ?? "auto")")
        parts.append("rate \(String(format: "%g", model.playbackRate))×")
        parts.append("muted \(model.isMuted ? "yes" : "no")")
        return parts.joined(separator: "  ·  ")
    }

    private func handleBlocked(_ url: URL, reason: PlayerNavigationReason) {
        if settings.values.playback.navigationPolicy == .allow {
            AniPlatform.openExternal(url)
            return
        }
        blocked = BlockedNavigation(url: url, reason: reason)
    }

    private var alertTitle: String {
        switch blocked?.reason {
        case .popup: return "Open this sponsored link?"
        case .unsupportedScheme: return "Open in another app?"
        case .externalPage, .none: return "Leave the player?"
        }
    }

    private var alertMessage: String {
        switch blocked?.reason {
        case .popup:
            return "The Ani.pm player opened an advertisement in a new tab. Ani.pm shows at most one every five minutes. AniOS never opens it without asking."
        case .unsupportedScheme:
            return "The player asked to open a link that another app handles."
        case .externalPage:
            return "A link inside the player points outside Ani.pm. It will open in your browser."
        case .none:
            return ""
        }
    }

    // MARK: - Formatting

    private var timeLabel: String {
        settings.values.playback.showRemainingTime
            ? "-\(timeLabel(max(0, model.duration - model.position)))"
            : "\(timeLabel(model.position)) / \(timeLabel(model.duration))"
    }

    private func timeLabel(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, secs) }
        return String(format: "%d:%02d", minutes, secs)
    }
}
