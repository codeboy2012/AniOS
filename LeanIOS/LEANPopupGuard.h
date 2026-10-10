//
//  LEANPopupGuard.h
//  Ani
//
//  Native popup policy for window.open / target=_blank / JS-created windows.
//  WebKit navigationType identifies activated link requests; untrusted script
//  popunders remain blocked. A small rate/cooldown limit bounds allowed windows.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString * const LEANPopupGuardDecisionLoggingKey;

typedef NS_ENUM(NSInteger, LEANPopupDecision) {
    LEANPopupDecisionAllowNewWindow,
    LEANPopupDecisionRedirectInPage,
    LEANPopupDecisionBlock,
};

@interface LEANPopupGuard : NSObject
+ (LEANPopupGuard *)shared;

/// Decides what to do with a window-creation request.
/// @param requestURL destination URL of the new window
/// @param isUserGesture YES when WebKit reports a user-activated link request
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
