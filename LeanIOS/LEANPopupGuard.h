//
//  LEANPopupGuard.h
//  Ani
//
//  Native popup policy for window.open / target=_blank / JS-created windows.
//
//  Policy (see README "Popup blocking"):
//   - A window request is a POPUP when the navigation has no user gesture
//     AND the initiator frame's page is already the app's main page.
//     User-initiated window.open (tap on a link with target=_blank) is
//     legitimate and is allowed.
//   - Popup requests to the app's first-party host are never blocked; they
//     are redirected INTO the existing web view (no visible blank window).
//   - Third-party script-initiated popups are blocked at the source: the
//     shell returns an empty WKWebView that is immediately closed, so no
//     blank window is ever presented and the initiating page keeps working.
//   - Rate limiting prevents popup loops: max N popups per rolling window
//     and max M consecutive blocked attempts, after which the initiator is
//     muted for a cooldown period.
//
//  This class is policy-only (no WebKit object creation) so it can be unit
//  tested without a web view.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString * const LEANPopupGuardDecisionLoggingKey;

typedef NS_ENUM(NSInteger, LEANPopupDecision) {
    LEANPopupDecisionAllowNewWindow,   // user-intent; caller creates the window normally
    LEANPopupDecisionRedirectInPage,   // load in the existing web view instead
    LEANPopupDecisionBlock,            // suppress (caller returns an empty, closed window)
};

@interface LEANPopupGuard : NSObject

+ (LEANPopupGuard *)shared;

/// Decides what to do with a window-creation request.
/// @param requestURL destination URL of the new window
/// @param isUserGesture YES when the request originates from a user tap
/// @param initiatorURL URL of the page requesting the new window
- (LEANPopupDecision)decisionForRequestURL:(nullable NSURL *)requestURL
                             isUserGesture:(BOOL)isUserGesture
                              initiatorURL:(nullable NSURL *)initiatorURL;

/// Recording hook: the shell reports what it actually did, so rate limits
/// and loop detection reflect reality.
- (void)recordDecision:(LEANPopupDecision)decision forRequestURL:(nullable NSURL *)requestURL;

/// Test/diagnostic hook: resets rate-limit state.
- (void)reset;

/// Current counters (diagnostics).
- (NSInteger)popupsBlockedTotal;
- (NSInteger)consecutiveBlocked;

@end

NS_ASSUME_NONNULL_END
