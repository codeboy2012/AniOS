import SwiftUI
import UIKit

/// Colours that follow the system appearance. Nothing here hard-codes light mode:
/// every colour resolves per trait collection, so the screen updates when iOS switches.
enum AniPalette {
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.47, green: 0.87, blue: 0.93, alpha: 1)
            : UIColor(red: 0.03, green: 0.40, blue: 0.47, alpha: 1)
    })

    static let highlight = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.98, green: 0.76, blue: 0.48, alpha: 1)
            : UIColor(red: 0.53, green: 0.30, blue: 0.03, alpha: 1)
    })

    /// Button fill with enough contrast for white label text in both appearances.
    static let buttonFill = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.09, green: 0.45, blue: 0.52, alpha: 1)
            : UIColor(red: 0.05, green: 0.35, blue: 0.41, alpha: 1)
    })

    static let card = Color(uiColor: .secondarySystemBackground)
    static let stroke = Color.primary.opacity(0.07)

    static var background: LinearGradient {
        LinearGradient(
            colors: [Color(uiColor: .systemBackground), Color(uiColor: .secondarySystemBackground)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// The native screen shown instead of an unavailable Ani page. It explains the most
/// likely reason, offers targeted steps, keeps the domain announcement visible, counts
/// down to the automatic retry and keeps the raw detail behind a disclosure.
struct AniOfflineScreen: View {
    let failure: AniFailure
    let countdown: Int?
    let retryDelay: Int
    let onRetry: () -> Void
    let onOpenURL: (URL) -> Void

    @State private var showDetails = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                header
                messageCard
                suggestionCard
                if failure.kind != .domainMoved {
                    announcementCard
                }
                retrySection
                diagnostics
            }
            .frame(maxWidth: 540)
            .padding(.horizontal, 22)
            .padding(.top, 64)
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity)
        }
        .background(AniPalette.background.ignoresSafeArea())
        .accessibilityElement(children: .contain)
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 14) {
            Image("AniSiteIcon")
                .resizable()
                .scaledToFit()
                .frame(width: 62, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(AniPalette.stroke)
                )
                .accessibilityHidden(true)

            HStack(spacing: 7) {
                Image(systemName: failure.symbolName)
                    .imageScale(.small)
                    .accessibilityHidden(true)
                Text(failure.categoryLabel.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(0.9)
            }
            .foregroundStyle(AniPalette.accent)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(AniPalette.accent.opacity(0.13)))
            .accessibilityLabel("Problem type: \(failure.categoryLabel)")
        }
    }

    // MARK: Message

    private var messageCard: some View {
        VStack(spacing: 10) {
            Text(failure.title)
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(failure.message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AniPalette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(AniPalette.stroke)
        )
    }

    // MARK: Suggestions

    private var suggestionCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("What you can try")
                .font(.caption.weight(.semibold))
                .tracking(0.5)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            ForEach(Array(failure.suggestions.enumerated()), id: \.offset) { index, suggestion in
                HStack(alignment: .top, spacing: 11) {
                    Text("\(index + 1)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AniPalette.accent)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(AniPalette.accent.opacity(0.13)))
                        .accessibilityHidden(true)

                    Text(suggestion)
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AniPalette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(AniPalette.stroke)
        )
    }

    // MARK: Domain announcement

    private var announcementCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(AniPalette.highlight)
                    .accessibilityHidden(true)
                Text("Ani has a new home")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
            }

            Text("“anipm.pk is our new domain.” ani.pm now only shows a move notice — anipm.pk is the address to use.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                onOpenURL(AniDomains.domainInfoURL)
            } label: {
                HStack(spacing: 6) {
                    Text("anipm.pk")
                        .font(.footnote.weight(.semibold))
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.bold))
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(Capsule().fill(AniPalette.accent.opacity(0.14)))
                .foregroundStyle(AniPalette.accent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open Ani’s official domain page, anipm.pk")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AniPalette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [AniPalette.accent.opacity(0.55), AniPalette.highlight.opacity(0.45)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }

    // MARK: Retry

    private var retrySection: some View {
        VStack(spacing: 12) {
            if let countdown {
                VStack(spacing: 7) {
                    Text(countdownText(countdown))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                        .accessibilityAddTraits(.updatesFrequently)

                    ProgressView(value: countdownProgress(countdown))
                        .tint(AniPalette.accent)
                        .frame(maxWidth: 220)
                }
                .transition(.opacity)
            }

            Button(action: onRetry) {
                Label("Try Again Now", systemImage: "arrow.clockwise")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.borderedProminent)
            .tint(AniPalette.buttonFill)
            .accessibilityHint("Stops the countdown and loads Ani immediately")

            HStack(spacing: 10) {
                if failure.offersSettings, let settings = URL(string: UIApplication.openSettingsURLString) {
                    secondaryButton("Settings", symbol: "gearshape", action: { onOpenURL(settings) })
                }
                if failure.offersStatusPage {
                    secondaryButton("Status", symbol: "waveform.path.ecg", action: { onOpenURL(AniDomains.statusURL) })
                }
                if failure.offersDomainInfo {
                    secondaryButton("anipm.pk", symbol: "safari", action: { onOpenURL(AniDomains.domainInfoURL) })
                }
            }
        }
    }

    private func secondaryButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
        }
        .buttonStyle(.bordered)
        .tint(AniPalette.accent)
    }

    private func countdownText(_ remaining: Int) -> String {
        if remaining <= 0 { return "Trying again…" }
        if remaining == 1 { return "Trying again in 1 second" }
        return "Trying again in \(remaining) seconds"
    }

    private func countdownProgress(_ remaining: Int) -> Double {
        guard retryDelay > 0 else { return 0 }
        let elapsed = retryDelay - max(0, min(remaining, retryDelay))
        return Double(elapsed) / Double(retryDelay)
    }

    // MARK: Diagnostics

    private var diagnostics: some View {
        VStack(alignment: .leading, spacing: 9) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { showDetails.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .rotationEffect(.degrees(showDetails ? 90 : 0))
                    Text("Technical details")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showDetails ? "Hide technical details" : "Show technical details")

            if showDetails {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(failure.diagnosticLines, id: \.self) { line in
                        Text(line)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(uiColor: .tertiarySystemFill))
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
