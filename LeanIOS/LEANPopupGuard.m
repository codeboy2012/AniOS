//
//  LEANPopupGuard.m
//  Ani
//
//  See LEANPopupGuard.h for the policy contract.
//

#import "LEANPopupGuard.h"

NSString * const LEANPopupGuardDecisionLoggingKey = @"LEANPopupGuardDecisionLogging";

// Tuning constants (documented in README "Popup blocking"):
static const NSInteger kMaxPopupsPerWindow = 5;          // per rolling 60s window
static const NSTimeInterval kRollingWindowSeconds = 60.0;
static const NSInteger kMaxConsecutiveBlocked = 8;       // triggers cooldown
static const NSTimeInterval kCooldownSeconds = 120.0;    // mutes popup creation from script

@interface LEANPopupGuard ()
@property (strong, nonatomic) NSMutableArray<NSDate *> *recentPopupTimestamps;
@property (assign, nonatomic) NSInteger consecutiveBlockedCount;
@property (strong, nonatomic) NSDate *mutedUntil;
@property (assign, nonatomic) NSInteger blockedTotal;
@end

@implementation LEANPopupGuard

+ (LEANPopupGuard *)shared
{
    static LEANPopupGuard *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[LEANPopupGuard alloc] init]; });
    return shared;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        self.recentPopupTimestamps = [NSMutableArray array];
    }
    return self;
}

#pragma mark - Helpers

+ (BOOL)isFirstPartyHost:(NSString *)host
{
    if (!host) return NO;
    return ([host isEqualToString:@"ani.pm"] || [host hasSuffix:@".ani.pm"]);
}

- (void)pruneRollingWindow:(NSDate *)now
{
    NSTimeInterval cutoff = [now timeIntervalSinceReferenceDate] - kRollingWindowSeconds;
    NSMutableArray<NSDate *> *keep = [NSMutableArray array];
    for (NSDate *ts in self.recentPopupTimestamps) {
        if ([ts timeIntervalSinceReferenceDate] > cutoff) [keep addObject:ts];
    }
    self.recentPopupTimestamps = keep;
}

- (BOOL)isMuted:(NSDate *)now
{
    return self.mutedUntil && [now timeIntervalSinceDate:self.mutedUntil] < 0;
}

#pragma mark - Decision

- (LEANPopupDecision)decisionForRequestURL:(NSURL *)requestURL
                             isUserGesture:(BOOL)isUserGesture
                              initiatorURL:(NSURL *)initiatorURL
{
    NSDate *now = [NSDate date];

    // 1. First-party destinations are never blocked as popups. They are
    //    routed into the existing web view when script-initiated (no blank
    //    window, no stacking), and allowed as a normal new window when the
    //    user explicitly tapped a target=_blank link.
    if ([LEANPopupGuard isFirstPartyHost:requestURL.host]) {
        return isUserGesture ? LEANPopupDecisionAllowNewWindow : LEANPopupDecisionRedirectInPage;
    }

    // 2. User-gesture window creation is legitimate (e.g. a link the user
    //    tapped that opens a new tab). The rolling rate limit and the loop
    //    cooldown apply: a page that floods window.open gets its window
    //    creation muted (see recordDecision), so repeated taps cannot stack
    //    arbitrary third-party windows.
    if (isUserGesture) {
        [self pruneRollingWindow:now];
        BOOL overRate = (NSInteger)self.recentPopupTimestamps.count >= kMaxPopupsPerWindow;
        if (overRate || [self isMuted:now]) {
            return LEANPopupDecisionBlock;
        }
        return LEANPopupDecisionAllowNewWindow;
    }

    // 3. From here on: script-initiated (no user gesture) third-party
    //    requests — the classic popunder pattern (e.g. ani.pm's
    //    d318g…cloudfront.net/?zapgd loader). Always suppressed: window.open
    //    returns null to the page, no window is created, playback and
    //    in-page navigation are unaffected. Legitimate new-window flows on
    //    a first-party page are covered by the RedirectInPage path above.
    return LEANPopupDecisionBlock;
}

- (void)recordDecision:(LEANPopupDecision)decision forRequestURL:(NSURL *)requestURL
{
    NSDate *now = [NSDate date];

    if (decision == LEANPopupDecisionAllowNewWindow) {
        [self.recentPopupTimestamps addObject:now];
        self.consecutiveBlockedCount = 0;
        return;
    }

    if (decision == LEANPopupDecisionBlock) {
        self.blockedTotal++;
        self.consecutiveBlockedCount++;
        if (self.consecutiveBlockedCount >= kMaxConsecutiveBlocked) {
            // Loop hardening: a page hammering window.open gets its script
            // popup window rate-limited as well, so even user-gesture
            // windows from that page stop opening during cooldown.
            self.mutedUntil = [NSDate dateWithTimeIntervalSinceNow:kCooldownSeconds];
            self.consecutiveBlockedCount = 0;
        }
    }
    // RedirectInPage is neutral: it is a navigation, not a popup event.
}

#pragma mark - Diagnostics

- (void)reset
{
    self.recentPopupTimestamps = [NSMutableArray array];
    self.consecutiveBlockedCount = 0;
    self.mutedUntil = nil;
    self.blockedTotal = 0;
}

- (NSInteger)popupsBlockedTotal { return self.blockedTotal; }
- (NSInteger)consecutiveBlocked { return self.consecutiveBlockedCount; }

@end
