//
//  LEANScreenTimeReporter.h
//  Ani
//
//  Screen Time web-usage attribution for Ani's embedded web content.
//
//  WHY THIS EXISTS
//  ---------------
//  Since iOS 26, WebKit installs its own internal STWebpageController for every
//  WKWebView that shows http(s) content while Screen Time restrictions are
//  enforced, and that controller *records web usage* for the visited domain
//  whenever the web content is persistent and visible. The result is that
//  Screen Time reports the embedded website (e.g. "ani.pm") as a separate web
//  activity alongside the app itself, even though the user never left the app.
//  (WebKit source: WKWebView.mm -installScreenTimeWebpageControllerIfNeeded /
//  _updateScreenTimeBasedOnWindowVisibility; Apple Developer Forums confirm the
//  two-entry behavior for WKWebView apps on iOS 26.)
//
//  WHAT THIS CLASS DOES
//  --------------------
//  It uses Apple's public, documented STWebpageController API (iOS 14+) the way
//  Apple documents it for apps that present web pages: one webpage controller
//  per web page, added on top of the web content, with its url kept in sync.
//  The controller is created with suppressUsageRecording = YES, which is the
//  documented, supported way to state that this web page's usage should NOT be
//  recorded as web usage (WebKit itself sets the same property for content that
//  is ephemeral or not visible). Web usage for ani.pm is therefore attributed
//  only to the Ani application, while app usage (com.ani.pm.ios) continues to
//  be recorded by iOS exactly as before.
//
//  WHAT THIS CLASS DOES NOT DO
//  ---------------------------
//  It does not touch Screen Time databases, does not spoof bundle identifiers,
//  does not disable Screen Time, and does not alter how the app itself is
//  counted. It also does not remove parental restrictions: the webview still
//  fails with WebKit's Screen Time error codes if a guardian blocks content,
//  exactly as before (the optional urlIsBlocked observation below is additive).
//
//  NO-OP BEHAVIOR
//  --------------
//  On OS versions where the ScreenTime framework is unavailable (framework is
//  weak-linked; it does not exist before iOS 26-era WebKit integrations), or
//  when the user disables "App-only Screen Time" in the sidebar settings, every
//  method is a safe no-op and behavior is identical to the pre-adoption shell.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Notification posted when the reporter's effective configuration changes
/// (attached controller created/destroyed). Object = LEANScreenTimeReporter.
FOUNDATION_EXPORT NSNotificationName const LEANScreenTimeReporterDidChange;

@interface LEANScreenTimeReporter : NSObject

/// YES when the reporter has an attached STWebpageController and is actively
/// managing it (framework available, adoption enabled).
@property (nonatomic, readonly, getter=isManagingWebpageController) BOOL managingWebpageController;

/// Mirror of the attached controller's suppressUsageRecording value.
@property (nonatomic, readonly) BOOL usageRecordingSuppressed;

/// The URL currently reported to the webpage controller (or nil).
@property (nonatomic, readonly, nullable) NSURL *reportedURL;

/// Convenience singleton. The web view controller owns its own instance;
/// this exists only for diagnostics/tests that need to inspect the active one.
@property (class, nonatomic, readonly) LEANScreenTimeReporter *sharedReporter;

/// User preference (persisted via the shared Content Blocking settings store).
/// Default YES. When NO, no controller is attached and the pre-existing
/// iOS behavior applies unchanged.
@property (nonatomic, assign, getter=isAttributionAdoptionEnabled) BOOL attributionAdoptionEnabled;

/// Call once from the web view controller's viewDidLoad with the controller's
/// root view: installs the STWebpageController view pinned (Auto Layout) on
/// top of all web content, with suppressUsageRecording = YES. Idempotent; a
/// no-op on OS builds where the ScreenTime framework is unavailable.
- (void)attachToWebView:(UIView *)rootView;

/// Call on every main-frame navigation: provisional (may fail) and commit.
- (void)updateURL:(nullable NSURL *)url;

/// Call when a video starts playing inside the web content.
- (void)mediaPlaybackDidStart;

/// Call when all videos stopped playing inside the web content.
- (void)mediaPlaybackDidStop;

/// Call on UIApplication.didBecomeActiveNotification (e.g. after activation
/// reconciliation in the shell) to re-assert suppression + URL.
- (void)applicationDidBecomeActive;

/// Call when the attached root view is torn down (adoption disabled, or the
/// reporter re-homes to a new root view on the next attach).
- (void)detach;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
