import Foundation
import WebKit

/// WebKit content rule lists used by the app.
///
/// WebKit matches `url-filter` against the resource URL but `if-domain` /
/// `unless-domain` against the *document* URL (see the WebKit content-blocker
/// documentation), so an ad rule that combined `url-filter: ".*"` with
/// `if-domain: ["*adhost.com"]` never blocked the ad host at all on Ani's pages.
/// The rules below match the third-party host in the URL itself, which can never
/// match `anipm.pk`, `ani.nz`, `ani.vg` or `ani.pm` and therefore cannot break
/// Ani's pages, artwork, player or streams.
enum AniContentFilters {
    /// Bump an identifier whenever its rule JSON changes: WKContentRuleListStore
    /// returns the *cached* compiled list for a known identifier.
    static let basicRuleListIdentifier = "AniBasicAdBlocker-v3"
    static let cosmeticRuleListIdentifier = "AniCosmeticFilters-v1"

    /// Third-party hosts that only serve advertising or tracking. Do not add a CDN
    /// that also serves page content (`settlar.io` hosts the video player, for
    /// example) and never add an Ani domain.
    static let blockedThirdPartyHosts = [
        // Observed on Ani today: the popunder/suurl script chain.
        "acscdn.com",
        "rapidadexchange.com",
        "doubleclick.net",
        "googlesyndication.com",
        "googleadservices.com",
        "adservice.google.com",
        "amazon-adsystem.com",
        "adnxs.com",
        "taboola.com",
        "outbrain.com",
        "popads.net",
        "propellerads.com",
        "exoclick.com",
        "trafficjunky.net",
        "adsterra.com",
        "adform.net",
        "adroll.com",
        "criteo.com",
        "yieldmo.com",
        "lijit.com",
        "smartadserver.com",
        "media.net"
    ]

    /// Resource types ad rules may block. `document` is deliberately absent so the
    /// blocker can never cancel a top-level page load.
    static let blockableResourceTypes = [
        "script", "image", "style-sheet", "font", "media", "raw", "popup", "svg-document"
    ]

    /// Cosmetic rules are the app's "Hide items": WebKit's own CSS hiding
    /// (`css-display-none`) applied before first paint. Every selector is scoped to
    /// Ani's pages and none of them touch navigation, the player, video, search or
    /// login.
    static let cosmeticSelectors: [(selector: String, purpose: String)] = [
        ("#dontfoid", "Transparent full-screen tap trap created by the popunder script."),
        (".backup-domain", "Domain-change announcement bar; the app shows its own notice instead."),
        ("ins.adsbygoogle", "Google ad slot."),
        ("iframe[id^=\"aswift_\"]", "Google ad iframe."),
        ("iframe[src*=\"doubleclick.net\"]", "DoubleClick ad iframe."),
        ("iframe[src*=\"googlesyndication.com\"]", "Google ad iframe."),
        ("div[id^=\"google_ads_\"]", "Google ad container."),
        ("div[id^=\"div-gpt-ad\"]", "Google Publisher Tag ad slot.")
    ]

    /// The selectors that are confirmed against Ani's live DOM. Compiling this small
    /// set is the fallback if WebKit rejects any of the wider rules.
    static let verifiedCosmeticSelectors = ["#dontfoid", ".backup-domain"]

    // MARK: Rule lists

    /// WebKit's content-blocker regex engine does not support alternation (`(a|b)`
    /// fails to compile with "Disjunctions are not supported yet"), so the host is
    /// followed by a character class and an end-of-URL variant instead.
    static func basicRules() -> [[String: Any]] {
        blockedThirdPartyHosts.flatMap { host -> [[String: Any]] in
            let hostPattern = host
                .split(separator: ".")
                .map { NSRegularExpression.escapedPattern(for: String($0)) }
                .joined(separator: "\\.")
            let patterns = [
                "^https?://([^/]+\\.)?\(hostPattern)[/:]",
                "^https?://([^/]+\\.)?\(hostPattern)$"
            ]
            return patterns.map { pattern in
                [
                    "trigger": [
                        "url-filter": pattern,
                        "resource-type": blockableResourceTypes
                    ],
                    "action": ["type": "block"]
                ]
            }
        }
    }

    static func cosmeticRules(selectors: [String] = cosmeticSelectors.map(\.selector)) -> [[String: Any]] {
        let documentDomains = AniDomains.liveHosts.flatMap { [$0, "*\($0)"] }
        return selectors.map { selector in
            [
                "trigger": [
                    "url-filter": ".*",
                    "if-domain": documentDomains
                ],
                "action": ["type": "css-display-none", "selector": selector]
            ]
        }
    }

    static func json(_ rules: [[String: Any]]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: rules, options: [])
        guard let text = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return text
    }

    // MARK: Compilation

    @MainActor
    static func compile(identifier: String, rules: [[String: Any]]) async throws -> WKContentRuleList {
        let encoded = try json(rules)
        return try await withCheckedThrowingContinuation { continuation in
            WKContentRuleListStore.default()?.compileContentRuleList(
                forIdentifier: identifier,
                encodedContentRuleList: encoded
            ) { list, error in
                if let list {
                    continuation.resume(returning: list)
                } else {
                    continuation.resume(throwing: error ?? CocoaError(.featureUnsupported))
                }
            }
        }
    }

    @MainActor
    static func compileBasicRuleList() async throws -> WKContentRuleList {
        try await compile(identifier: basicRuleListIdentifier, rules: basicRules())
    }

    /// Compiles the cosmetic list, falling back to the verified selectors if WebKit
    /// rejects a wider rule. Returns nil (and cosmetic hiding is simply off) when even
    /// that fails, so a bad rule can never take the app down.
    @MainActor
    static func compileCosmeticRuleList() async -> WKContentRuleList? {
        do {
            return try await compile(identifier: cosmeticRuleListIdentifier, rules: cosmeticRules())
        } catch {
            NSLog("Ani cosmetic rules failed to compile: %@", String(describing: error))
        }
        do {
            return try await compile(
                identifier: cosmeticRuleListIdentifier + "-core",
                rules: cosmeticRules(selectors: verifiedCosmeticSelectors)
            )
        } catch {
            NSLog("Ani core cosmetic rules failed to compile: %@", String(describing: error))
        }
        return nil
    }
}
