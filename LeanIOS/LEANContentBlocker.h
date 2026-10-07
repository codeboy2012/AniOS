//
//  LEANContentBlocker.h
//  Ani
//
//  Native, WebKit-supported content blocking for Ani.
//
//  Compiles a small, curated WKContentRuleList per category ("ads",
//  "trackers", "popups") and attaches it to every app-created WKWebView.
//  Rule sources live in the bundle as JSON resources:
//      blocker-ads.json, blocker-trackers.json, blocker-popups.json
//
//  Design constraints (see README "Content blocking"):
//   - Conservative: functioning video playback always wins. Every rule is
//     domain-targeted at known ad/tracker/popup infrastructure; nothing
//     blocks ani.pm first-party resources, its API, its media, or the
//     player's own CDN dependencies. Playback-critical hosts are additionally
//     protected by an explicit allowlist checked BEFORE any rule applies.
//   - Modifiable at runtime via persisted NSUserDefaults settings
//     (tracker/ads/popups toggles). Toggling only touches WKUserContentController
//     rule lists — it never reloads the page or touches cookies/storage, so
//     login state is preserved.
//   - The system does NOT inject JavaScript into pages.
//

#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString * const LEANBlockerSettingsChangedNotification;

@interface LEANContentBlocker : NSObject

+ (LEANContentBlocker *)shared;

/// Installs (or removes, per current settings) the rule lists on the given
/// web view's userContentController. Safe to call multiple times; only acts
/// when the installed set differs from the desired set. Also registers the
/// caller for settings-change updates.
- (void)applyToWebView:(WKWebView *)webView;

/// Re-evaluates settings on every web view previously seen via applyToWebView:
/// (called automatically when a settings toggle changes).
- (void)reapplyToAllWebViews;

/// Settings (persisted in NSUserDefaults, defaults ON — privacy-friendly).
- (BOOL)adsEnabled;
- (BOOL)trackersEnabled;
- (BOOL)popupsEnabled;
- (void)setAdsEnabled:(BOOL)enabled;
- (void)setTrackersEnabled:(BOOL)enabled;
- (void)setPopupsEnabled:(BOOL)enabled;

/// YES if the given URL is on the playback/first-party allowlist (never to be
/// blocked by rules). Exposed for diagnostics and tests.
+ (BOOL)isAllowlistedPlaybackOrFirstPartyURL:(NSURL *)url;

@end

NS_ASSUME_NONNULL_END
