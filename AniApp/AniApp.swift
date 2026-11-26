import SwiftUI
import UIKit
import WebKit

@main
struct AniApp: App {
    var body: some Scene {
        WindowGroup {
            BrowserScreen()
        }
    }
}

/// Hosts the web view and owns the failure screen, the automatic retry countdown and
/// the ad-blocker status toast. Appearance follows the system: there is no forced
/// colour scheme, so light, dark and live system changes all apply.
struct BrowserScreen: View {
    @StateObject private var network = AniNetworkMonitor()
    @State private var failure: AniFailure?
    @State private var countdown: Int?
    @State private var loadGeneration = 0
    @State private var blockerMessage: String?
    @State private var blockerDismissTask: Task<Void, Never>?

    private let retryDelay = 5

    var body: some View {
        ZStack(alignment: .top) {
            AniPalette.background
                .ignoresSafeArea()

            AniWebView(
                loadGeneration: loadGeneration,
                networkSnapshot: { network.currentSnapshot() },
                onPageReady: { _ in
                    failure = nil
                    countdown = nil
                },
                onPageFailure: { newFailure in
                    failure = newFailure
                },
                onAdBlockerStatus: { showBlockerStatus($0) },
                onCreate: { _ in }
            )
            .ignoresSafeArea()
            .opacity(failure == nil ? 1 : 0)
            .allowsHitTesting(failure == nil)

            if let failure {
                AniOfflineScreen(
                    failure: failure,
                    countdown: countdown,
                    retryDelay: retryDelay,
                    onRetry: retryNow,
                    onOpenURL: open
                )
                .transition(.opacity)
            }

            if let blockerMessage {
                blockerToast(blockerMessage)
            }
        }
        .task(id: failure?.id) { await runRetryCountdown() }
        .onChange(of: network.isSatisfied) { online in
            if online {
                if failure != nil { retryNow() }
            } else if failure == nil {
                showOfflineScreen()
            }
        }
        .onAppear {
            if !network.isSatisfied { showOfflineScreen() }
        }
        .onDisappear {
            blockerDismissTask?.cancel()
            countdown = nil
        }
    }

    // MARK: Retry

    /// Counts down from `retryDelay` once per second. `.task(id:)` cancels this when
    /// the failure changes (a manual retry, or a new failure) and when the view goes
    /// away, so there is only ever one countdown and one navigation in flight.
    private func runRetryCountdown() async {
        guard failure != nil else {
            countdown = nil
            return
        }
        for remaining in stride(from: retryDelay, through: 1, by: -1) {
            countdown = remaining
            do {
                try await Task.sleep(nanoseconds: 1_000_000_000)
            } catch {
                return
            }
        }
        countdown = nil
        guard failure != nil, !Task.isCancelled else { return }
        retryNow()
    }

    private func retryNow() {
        countdown = nil
        failure = nil
        loadGeneration += 1
    }

    private func showOfflineScreen() {
        let snapshot = network.currentSnapshot()
        let context = AniFailureContext(
            requestedURL: nil,
            attemptedHosts: [],
            network: snapshot,
            statusCode: nil,
            error: nil,
            note: nil
        )
        let offline = AniFailure.make(kind: snapshot.offlineFailureKind(), context: context)
        withAnimation(.easeInOut(duration: 0.2)) {
            failure = offline
        }
    }

    private func open(_ url: URL) {
        UIApplication.shared.open(url)
    }

    // MARK: Ad-blocker status

    private func showBlockerStatus(_ message: String) {
        blockerDismissTask?.cancel()
        blockerMessage = message
        blockerDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            if blockerMessage == message { blockerMessage = nil }
        }
    }

    private func blockerToast(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: message.hasPrefix("uBlock") ? "hand.raised.fill" : "hand.raised.slash")
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline.weight(.medium))
            Spacer(minLength: 8)
            Button {
                blockerMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .padding(6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(AniPalette.stroke))
        .padding(.horizontal, 14)
        .padding(.top, 54)
    }
}
