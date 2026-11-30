import SwiftUI

// MARK: - Palette

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }

    /// A colour that follows the system appearance with the Ani palette.
    static func aniDynamic(light: UInt32, dark: UInt32) -> Color {
        #if os(macOS)
        return Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let value = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                           green: CGFloat((value >> 8) & 0xFF) / 255,
                           blue: CGFloat(value & 0xFF) / 255,
                           alpha: 1)
        })
        #else
        return Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((value >> 16) & 0xFF) / 255,
                           green: CGFloat((value >> 8) & 0xFF) / 255,
                           blue: CGFloat(value & 0xFF) / 255,
                           alpha: 1)
        })
        #endif
    }

    /// Yuzu — the default accent. Fills only; text on it is ink.
    static let aniAccent = Color(hex: 0xC8FF4D)
    static let aniAccentSoft = Color.aniAccent.opacity(0.16)

    static let aniCanvas = Color.aniDynamic(light: 0xF5F3EC, dark: 0x08090C)
    static let aniSurface = Color.aniDynamic(light: 0xFFFFFF, dark: 0x12141A)
    static let aniSurfaceRaised = Color.aniDynamic(light: 0xECE9E0, dark: 0x1B1F27)
    static let aniHairline = Color.aniDynamic(light: 0xDED9CC, dark: 0x252A34)
    static let aniToggleOff = Color.aniDynamic(light: 0xC6C6CB, dark: 0x4A4D55)
    static let aniInk = Color.aniDynamic(light: 0x111318, dark: 0xF2F3EE)
    static let aniOnAccent = Color(hex: 0x0A0C08)
    static let aniImageScrim = Color.black.opacity(0.55)
}

// MARK: - Metrics and type

enum AniMetrics {
    static let cardWidth: CGFloat = 128
    static let posterAspect: CGFloat = 2.0 / 3.0
    static let heroAspect: CGFloat = 16.0 / 9.0
    static let corner: CGFloat = 12
    static let gutter: CGFloat = 20
    static let sectionSpacing: CGFloat = 34
    static let railSpacing: CGFloat = 12
    /// Reading width for details and settings on iPad and Mac.
    static let readableWidth: CGFloat = 980
}

enum AniType {
    static let display = Font.system(.largeTitle, design: .default, weight: .heavy)
    static let title = Font.system(.title2, design: .default, weight: .bold)
    static let headline = Font.system(.headline, design: .default, weight: .semibold)
    static let body = Font.system(.callout, design: .default)
    static let caption = Font.system(.caption, design: .default)
    static let label = Font.system(.caption, design: .rounded, weight: .semibold)
    static let mono = Font.system(.caption2, design: .monospaced, weight: .medium)
    static let eyebrow = Font.system(.caption2, design: .rounded, weight: .bold)
}

// MARK: - Theme

/// Every visual choice the viewer can make, resolved once and read by the
/// shared components through the environment. A component never calls
/// `SettingsStore` directly, so the same card renders correctly in the app, in
/// a preview and in a test.
struct AniTheme: Equatable {
    var accent: AccentChoice = .yuzu
    var density: Density = .comfortable
    var posterAspect: CGFloat = AniMetrics.posterAspect
    var posterCorner: CGFloat = AniMetrics.corner
    var cornerStyle: CornerStyle = .continuous
    var showsTitle = true
    var showsMetadata = true
    var showsScore = true
    var scoreDecimals = 1
    var gutter: CGFloat = AniMetrics.gutter
    var railSpacing: CGFloat = AniMetrics.railSpacing
    var sectionSpacing: CGFloat = AniMetrics.sectionSpacing
    var hairlineOpacity: Double = 0.55
    var showsDividers = true
    var uppercaseHeaders = false
    var animateCards = true
    var materialIntensity: Double = 0.72
    var usesGlass = true
    var background: BackgroundStyle = .canvas
    var heroStyle: HeroStyle = .banner
    var heroShowsSynopsis = true
    var heroShowsScore = true
    var heroFullBleed = true
    var showsWordmark = true
    var showsScrollIndicators = false
    var gridMaxWidth: CGFloat = 160
    var compactRows = false
    var showsPosterBorder = true
    var showsPosterShadow = true
    var reducedMotion = false
    var reducesTransparency = false
    var boostsContrast = false

    init() {}

    init(_ settings: AppSettings) {
        let a = settings.appearance
        accent = a.accent
        density = a.density
        posterAspect = a.posterShape.aspectRatio
        posterCorner = CGFloat(a.posterCorner) * a.density.scale
        cornerStyle = a.cornerStyle
        showsTitle = a.cardShowsTitle
        showsMetadata = a.cardShowsMetadata
        showsScore = a.cardShowsScore
        scoreDecimals = a.scoreDecimals
        gutter = CGFloat(a.gutter)
        railSpacing = CGFloat(a.railSpacing)
        sectionSpacing = CGFloat(a.sectionSpacing)
        hairlineOpacity = a.hairlineOpacity
        showsDividers = a.showDividers
        uppercaseHeaders = a.uppercaseSectionHeaders
        animateCards = a.animateCards
        materialIntensity = a.materialIntensity
        usesGlass = true
        background = a.background
        heroStyle = a.heroStyle
        heroShowsSynopsis = a.heroShowsSynopsis
        heroShowsScore = a.heroShowsScore
        heroFullBleed = a.heroFullBleed
        showsWordmark = a.showWordmark
        showsScrollIndicators = a.showScrollIndicators
        gridMaxWidth = CGFloat(a.gridMaxWidth)
        compactRows = settings.home.compactRows
        showsPosterBorder = a.posterBorder
        showsPosterShadow = a.posterShadow
        reducedMotion = settings.accessibility.reduceMotion.reducesMotion
        reducesTransparency = settings.accessibility.reduceTransparency
        boostsContrast = settings.accessibility.increaseContrast
            || settings.accessibility.minimumSecondaryContrast
    }

    /// Secondary text that stays legible when the viewer asks for more contrast.
    var secondaryText: Color {
        boostsContrast ? Color.aniInk.opacity(0.78) : Color.secondary
    }

    var accentColor: Color {
        guard let hex = accent.hex else { return .aniAccent }
        return Color(hex: hex)
    }

    /// The colour the compact navigation scrim fades from. It matches the top
    /// of the selected page background so the bar never introduces a second,
    /// differently coloured surface.
    var navigationBase: Color {
        switch background {
        case .midnight: return Color(hex: 0x05060A)
        case .canvas, .gradient: return .aniCanvas
        }
    }

    var cornerRadius: CGFloat { max(0, posterCorner) }

    func shape(_ radius: CGFloat? = nil) -> RoundedRectangle {
        let value = radius ?? cornerRadius
        return RoundedRectangle(cornerRadius: value,
                                style: cornerStyle == .circular ? .circular : .continuous)
    }
}

private struct AniThemeKey: EnvironmentKey {
    static let defaultValue = AniTheme()
}

extension EnvironmentValues {
    var aniTheme: AniTheme {
        get { self[AniThemeKey.self] }
        set { self[AniThemeKey.self] = newValue }
    }
}

extension View {
    func aniTheme(_ theme: AniTheme) -> some View {
        environment(\.aniTheme, theme)
    }
}

// MARK: - Background

/// The page background. A single view owns it, so a screen cannot forget the
/// canvas and end up with a white flash between sections.
struct AniBackground: View {
    @Environment(\.aniTheme) private var theme

    var body: some View {
        switch theme.background {
        case .canvas:
            Color.aniCanvas
        case .gradient:
            ZStack {
                Color.aniCanvas
                RadialGradient(colors: [theme.accentColor.opacity(0.10), .clear],
                               center: .topLeading,
                               startRadius: 12,
                               endRadius: 620)
                LinearGradient(colors: [.clear, Color.aniCanvas],
                               startPoint: .center,
                               endPoint: .bottom)
            }
            .ignoresSafeArea()
        case .midnight:
            ZStack {
                Color(hex: 0x05060A)
                RadialGradient(colors: [theme.accentColor.opacity(0.12), .clear],
                               center: .top,
                               startRadius: 10,
                               endRadius: 700)
            }
            .ignoresSafeArea()
        }
    }
}

/// A top scrim for the compact navigation bar. It is deliberately a gradient,
/// not a material or a bar: opaque enough behind the status bar and title to
/// keep them legible, then fully clear before it reaches the page content.
struct AniTopNavigationFade: View {
    @Environment(\.aniTheme) private var theme

    var body: some View {
        LinearGradient(stops: [
            .init(color: theme.navigationBase.opacity(0.97), location: 0.00),
            .init(color: theme.navigationBase.opacity(0.86), location: 0.34),
            .init(color: theme.navigationBase.opacity(0.55), location: 0.62),
            .init(color: theme.navigationBase.opacity(0.20), location: 0.84),
            .init(color: theme.navigationBase.opacity(0.00), location: 1.00)
        ], startPoint: .top, endPoint: .bottom)
        .frame(maxWidth: .infinity)
        .frame(height: 188)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Toggle

/// One switch shape for every setting. Styling a Toggle keeps its native
/// accessibility, binding and disabled semantics while standardising the
/// track, thumb and motion across iOS and macOS.
struct AniToggleStyle: ToggleStyle {
    @Environment(\.aniTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Capsule(style: .continuous)
            .fill(configuration.isOn ? theme.accentColor : Color.aniToggleOff)
            .frame(width: 51, height: 31)
            .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                Circle()
                    .fill(.white)
                    .padding(2)
                    .shadow(color: .black.opacity(0.16), radius: 1, y: 0.5)
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            }
            .contentShape(Capsule(style: .continuous))
            .onTapGesture {
                toggle(configuration)
            }
            .opacity(isEnabled ? 1 : 0.45)
            .accessibilityElement()
            .accessibilityAddTraits(.isToggle)
            .accessibilityValue(configuration.isOn ? "On" : "Off")
            .accessibilityAction {
                toggle(configuration)
            }
    }

    private func toggle(_ configuration: Configuration) {
        guard isEnabled else { return }
        withAnimation(theme.reducedMotion ? nil : .snappy(duration: 0.18)) {
            configuration.isOn.toggle()
        }
    }
}

// MARK: - Glass

/// The app's one material treatment. `intensity` lets the viewer make panels
/// more or less opaque; nothing else in the app invents its own blur.
struct AniGlass: ViewModifier {
    @Environment(\.aniTheme) private var theme
    var radius: CGFloat = 16
    var enabled = true

    @ViewBuilder
    func body(content: Content) -> some View {
        // iOS/iPadOS 26 and macOS 26 draw real Liquid Glass. Earlier systems
        // keep the material approximation, and reduced transparency always
        // gets the solid surface below.
        if #available(iOS 26.0, macOS 26.0, *),
           theme.usesGlass, enabled, !theme.reducesTransparency {
            content.glassEffect(.regular, in: theme.shape(radius))
        } else {
            content.background {
                legacyBackground
            }
        }
    }

    @ViewBuilder
    private var legacyBackground: some View {
        if theme.usesGlass && enabled && !theme.reducesTransparency {
            theme.shape(radius)
                .fill(.ultraThinMaterial)
                .overlay {
                    theme.shape(radius)
                        .fill(Color.aniCanvas.opacity((1 - theme.materialIntensity) * 0.55))
                }
                .overlay {
                    theme.shape(radius)
                        .strokeBorder(
                            LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)],
                                           startPoint: .topLeading,
                                           endPoint: .bottomTrailing),
                            lineWidth: 0.8
                        )
                }
                .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
        } else {
            theme.shape(radius)
                .fill(Color.aniSurface)
                .overlay { theme.shape(radius).strokeBorder(Color.aniHairline.opacity(0.6), lineWidth: 0.5) }
        }
    }
}

extension View {
    func aniGlass(radius: CGFloat = 16, enabled: Bool = true) -> some View {
        modifier(AniGlass(radius: radius, enabled: enabled))
    }
}

// MARK: - Mark

/// The app mark: a leaning four-point sparkle. It echoes the Ani.pm identity
/// without copying the provider's raster artwork, and stays crisp at any size
/// because it is a path.
struct AniSparkle: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let points = [
            CGPoint(x: rect.minX + w * 0.52, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY + h * 0.40),
            CGPoint(x: rect.minX + w * 0.50, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.minY + h * 0.58)
        ]
        let centre = CGPoint(x: rect.midX + w * 0.01, y: rect.midY)
        var path = Path()
        path.move(to: points[0])
        for index in 0..<points.count {
            let from = points[index]
            let to = points[(index + 1) % points.count]
            let control1 = CGPoint(x: from.x + (centre.x - from.x) * 0.30,
                                   y: from.y + (centre.y - from.y) * 0.30)
            let control2 = CGPoint(x: to.x + (centre.x - to.x) * 0.30,
                                   y: to.y + (centre.y - to.y) * 0.30)
            path.addCurve(to: to, control1: control1, control2: control2)
        }
        path.closeSubpath()
        return path
    }
}

struct AniMark: View {
    var size: CGFloat = 18
    var colour: Color?

    @Environment(\.aniTheme) private var theme

    var body: some View {
        AniSparkle()
            .fill(colour ?? theme.accentColor)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct AniWordmark: View {
    @Environment(\.aniTheme) private var theme

    var body: some View {
        HStack(spacing: 7) {
            AniMark(size: 15)
            Text("ANI")
                .font(.system(.subheadline, design: .rounded, weight: .black))
                .tracking(2.4)
                .foregroundStyle(Color.aniInk)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ani")
    }
}

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var subtitle: String?
    var trailing: String?
    var actionTitle: String?
    var action: (() -> Void)?

    @Environment(\.aniTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(theme.uppercaseHeaders ? title.uppercased() : title)
                    .font(AniType.title)
                    .tracking(theme.uppercaseHeaders ? 0.8 : 0)
                    .foregroundStyle(Color.aniInk)
                if let subtitle {
                    Text(subtitle)
                        .font(AniType.caption)
                        .foregroundStyle(theme.secondaryText)
                }
            }
            Spacer(minLength: 8)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(AniType.label)
                    .foregroundStyle(theme.accentColor)
                    .buttonStyle(.plain)
            } else if let trailing {
                Text(trailing)
                    .font(AniType.label)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Artwork

/// Wide artwork whose height is driven by its aspect ratio, not by its content.
struct BannerImage: View {
    let url: URL?
    var ratio: CGFloat = AniMetrics.heroAspect
    var maxHeight: CGFloat?

    @Environment(\.aniTheme) private var theme
    @State private var image: AniImage?

    var body: some View {
        Color.aniSurfaceRaised
            .aspectRatio(ratio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .frame(maxHeight: maxHeight)
            .overlay {
                if let image {
                    Image(aniImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                } else {
                    LinearGradient(colors: [Color.aniSurfaceRaised, Color.aniSurface],
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing)
                }
            }
            .clipped()
            .task(id: url) {
                guard let url else { image = nil; return }
                if let cached = await PosterLoader.shared.image(for: url) {
                    withAnimation(theme.reducedMotion ? nil : .easeOut(duration: 0.18)) {
                        image = cached
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

/// Poster artwork with an optional score badge; used by every grid and rail.
struct AnimeCard: View {
    let title: AnimeTitle
    /// `nil` lets the card fill its grid column; a value fixes it (rails).
    var width: CGFloat? = nil
    var showsMetadata: Bool? = nil
    var showsScoreBadge: Bool? = nil
    var showsViewsBadge: Bool? = nil

    @Environment(\.aniTheme) private var theme
    @State private var hovering = false

    private var metadataVisible: Bool { showsMetadata ?? theme.showsMetadata }
    private var scoreVisible: Bool { (showsScoreBadge ?? true) && theme.showsScore }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PosterImage(url: title.posterURL,
                        aspectRatio: theme.posterAspect,
                        cornerRadius: theme.cornerRadius,
                        showsBorder: theme.showsPosterBorder,
                        showsShadow: theme.showsPosterShadow)
                .frame(width: width)
                .overlay(alignment: .topTrailing) {
                    if scoreVisible, let score = title.score {
                        Text(String(format: "%.\(theme.scoreDecimals)f", score))
                            .font(AniType.label)
                            .monospacedDigit()
                            .foregroundStyle(Color.aniOnAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(theme.accentColor, in: Capsule())
                            .padding(7)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if showsViewsBadge ?? false, let views = title.views {
                        Text(Self.compact(views) + " views")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.42), in: Capsule())
                            .padding(7)
                    }
                }

            if theme.showsTitle {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.aniInk)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if metadataVisible {
                        Text(title.metadataLine.isEmpty ? "Anime" : title.metadataLine)
                            .font(AniType.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(width: width, alignment: .leading)
            }
        }
        .frame(width: width)
        .scaleEffect(hovering && theme.animateCards ? 1.02 : 1)
        .animation(theme.reducedMotion ? nil : .snappy(duration: 0.18), value: hovering)
        .modifier(HoverEffect(active: $hovering))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title.title). \(title.metadataLine)")
        .accessibilityAddTraits(.isButton)
    }

    static func compact(_ value: Int) -> String {
        switch value {
        case 1_000_000...:
            return String(format: "%.1fM", Double(value) / 1_000_000)
        case 1_000...:
            return String(format: "%.1fK", Double(value) / 1_000)
        default:
            return "\(value)"
        }
    }
}

// MARK: - Hero

/// The featured title. Three layouts share one information hierarchy so the
/// iPad, iPhone and Mac versions never drift apart.
struct HeroFeature: View {
    let title: AnimeTitle
    var onPlay: (() -> Void)?
    var onOpen: (() -> Void)?

    @Environment(\.aniTheme) private var theme

    var body: some View {
        Group {
            switch theme.heroStyle {
            case .banner: banner
            case .split: split
            case .minimal: minimal
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var banner: some View {
        VStack(alignment: .leading, spacing: 0) {
            BannerImage(url: title.bannerURL ?? title.posterURL,
                        maxHeight: theme.heroFullBleed ? 420 : 300)
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [.clear, Color.aniCanvas],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 64)
                        .allowsHitTesting(false)
                }

            copyBlock
                .padding(.horizontal, theme.gutter)
                .padding(.top, 14)
        }
    }

    private var split: some View {
        HStack(alignment: .top, spacing: 16) {
            PosterImage(url: title.posterURL,
                        aspectRatio: theme.posterAspect,
                        cornerRadius: theme.cornerRadius,
                        showsBorder: theme.showsPosterBorder,
                        showsShadow: true)
                .frame(width: 132)
            copyBlock
        }
        .padding(.horizontal, theme.gutter)
    }

    private var minimal: some View {
        HStack(spacing: 14) {
            PosterImage(url: title.posterURL,
                        aspectRatio: theme.posterAspect,
                        cornerRadius: 10)
                .frame(width: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text("FEATURED")
                    .font(AniType.eyebrow)
                    .tracking(1.6)
                    .foregroundStyle(theme.accentColor)
                Text(title.title)
                    .font(AniType.headline)
                    .foregroundStyle(Color.aniInk)
                    .lineLimit(2)
                Text(title.metadataLine)
                    .font(AniType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if onPlay != nil {
                playButton
            }
        }
        .padding(14)
        .aniGlass(radius: 18)
        .padding(.horizontal, theme.gutter)
    }

    private var copyBlock: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("FEATURED NOW")
                .font(AniType.eyebrow)
                .tracking(1.8)
                .foregroundStyle(theme.accentColor)

            Text(title.title)
                .font(AniType.display)
                .foregroundStyle(Color.aniInk)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .onTapGesture { onOpen?() }

            HStack(spacing: 6) {
                if theme.heroShowsScore, let score = title.score {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(theme.accentColor)
                    Text(String(format: "%.\(theme.scoreDecimals)f", score))
                        .foregroundStyle(Color.aniInk)
                        .monospacedDigit()
                }
                Text(title.metadataLine)
                if let status = title.status {
                    Text("·")
                    Text(status)
                }
            }
            .font(AniType.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)

            if theme.heroShowsSynopsis, let synopsis = title.synopsis, !synopsis.isEmpty {
                Text(synopsis)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .padding(.top, 2)
            }

            HStack(spacing: 12) {
                if onPlay != nil {
                    playButton
                }
                if let onOpen {
                    Button("Details", action: onOpen)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.aniInk)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color.aniSurfaceRaised, in: Capsule())
                        .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 4)
        }
    }

    private var playButton: some View {
        Button {
            onPlay?()
        } label: {
            Label("Watch", systemImage: "play.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.aniOnAccent)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(theme.accentColor, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Watch \(title.title)")
    }
}

/// A compact episode or update row.
struct MediaRow: View {
    let title: String
    let subtitle: String
    let poster: URL?
    var trailing: String?

    @Environment(\.aniTheme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            PosterImage(url: poster,
                        aspectRatio: theme.posterAspect,
                        cornerRadius: 8,
                        showsBorder: theme.showsPosterBorder)
                .frame(width: theme.compactRows ? 36 : 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.aniInk)
                    .lineLimit(2)
                Text(subtitle)
                    .font(AniType.caption)
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing)
                    .font(AniType.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(theme.compactRows ? 8 : 10)
        .background(Color.aniSurface, in: theme.shape(14))
        .overlay {
            theme.shape(14).strokeBorder(Color.aniHairline.opacity(theme.hairlineOpacity), lineWidth: 0.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(subtitle)")
    }
}

// MARK: - Rails

struct RailSection<Content: View>: View {
    let title: String
    var subtitle: String?
    var trailing: String?
    var actionTitle: String?
    var action: (() -> Void)?
    @ViewBuilder var content: Content

    @Environment(\.aniTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: title,
                          subtitle: subtitle,
                          trailing: trailing,
                          actionTitle: actionTitle,
                          action: action)
                .padding(.horizontal, theme.gutter)
            content
        }
    }
}

// MARK: - Small pieces

struct MetaChip: View {
    let text: String
    var highlighted = false

    @Environment(\.aniTheme) private var theme

    var body: some View {
        Text(text)
            .font(AniType.label)
            .foregroundStyle(highlighted ? Color.aniOnAccent : Color.aniInk.opacity(0.85))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(highlighted ? theme.accentColor : Color.aniSurfaceRaised, in: Capsule())
    }
}

/// Loading / empty / failure placeholders, shared by every screen.
struct StatusView: View {
    enum Kind {
        case loading(String)
        case empty(title: String, message: String, symbol: String)
        case failure(APIError)
    }

    let kind: Kind
    var retry: (() -> Void)?

    @Environment(\.aniTheme) private var theme

    var body: some View {
        switch kind {
        case .loading(let message):
            VStack(spacing: 14) {
                ProgressView()
                    .tint(theme.accentColor)
                Text(message)
                    .font(AniType.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 64)
            .accessibilityElement(children: .combine)

        case let .empty(title, message, symbol):
            ContentUnavailableView(title,
                                   systemImage: symbol,
                                   description: Text(message))

        case .failure(let error):
            ContentUnavailableView {
                Label("Couldn’t load this", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error.localizedDescription)
            } actions: {
                if let retry {
                    Button(error.isRetryable ? "Try Again" : "Reload", action: retry)
                        .buttonStyle(.borderedProminent)
                        .tint(theme.accentColor)
                        .foregroundStyle(Color.aniOnAccent)
                }
            }
        }
    }
}

/// A quiet progress bar used by Continue Watching.
struct ProgressBar: View {
    let value: Double

    @Environment(\.aniTheme) private var theme

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.28))
                Capsule()
                    .fill(theme.accentColor)
                    .frame(width: max(2, proxy.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

/// Hover tracking on the Mac, a no-op elsewhere.
struct HoverEffect: ViewModifier {
    @Binding var active: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(macOS)
        content.onHover { active = $0 }
        #else
        content
        #endif
    }
}

/// One prominent action, used by empty states and the player.
struct AniPrimaryButton: View {
    let title: String
    var symbol: String?
    var action: () -> Void

    @Environment(\.aniTheme) private var theme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.subheadline.weight(.bold))
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Color.aniOnAccent)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(theme.accentColor, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
