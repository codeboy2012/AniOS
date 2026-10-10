//
//  LEANPopupGuard.m
//  Ani
//
//  See LEANPopupGuard.h for the policy contract.
//

#import "LEANPopupGuard.h"

@interface LEANPopupGuard ()
@property (strong, nonatomic) NSMutableArray<NSDate *> *recentPopupTimestamps;
@property (assign, nonatomic) NSInteger consecutiveBlockedCount;
@property (strong, nonatomic) NSDate *mutedUntil;
@property (assign, nonatomic) NSInteger blockedTotal;
@end

NSString * const LEANPopupGuardDecisionLoggingKey = @"LEANPopupGuardDecisionLogging";

// Tuning constants (documented in README "Popup blocking"):
static const NSInteger kMaxPopupsPerWindow = 5;          // per rolling 60s window
static const NSTimeInterval kRollingWindowSeconds = 60.0;
static const NSInteger kMaxConsecutiveBlocked = 8;       // triggers cooldown
static const NSTimeInterval kCooldownSeconds = 120.0;    // mutes popup creation from script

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

    // The rolling limit applies to all new windows, including first-party.
    // Mute state is considered below, after URL scheme validation.
    if (isUserGesture) [self pruneRollingWindow:now];
    if (!requestURL) return LEANPopupDecisionBlock;
    NSString *scheme = requestURL.scheme.lowercaseString;
    if (![@[@"https", @"http"] containsObject:scheme] && ![requestURL.absoluteString isEqualToString:@"about:blank"]) return LEANPopupDecisionBlock;

    // 1. First-party destinations are never blocked as popups. They are
    //    routed into the existing web view when script-initiated (no blank
    //    window, no stacking), and allowed as a normal new window when WebKit
    //    reports an activated link navigation.
    if ([LEANPopupGuard isFirstPartyHost:requestURL.host]) {
        if (isUserGesture && (self.recentPopupTimestamps.count >= kMaxPopupsPerWindow || [self isMuted:now])) return LEANPopupDecisionBlock;
        return isUserGesture ? LEANPopupDecisionAllowNewWindow : LEANPopupDecisionRedirectInPage;
    }

    // 2. Link-activated window creation is legitimate. The rolling rate
    //    cooldown apply: a page that floods window.open gets its window
    //    creation muted (see recordDecision), so repeated link activations
    //    cannot stack arbitrary windows.
    //    arbitrary third-party windows.
    if (isUserGesture) {
        [self pruneRollingWindow:now];
        BOOL overRate = (NSInteger)self.recentPopupTimestamps.count >= kMaxPopupsPerWindow;
        if (overRate || [self isMuted:now]) {
            return LEANPopupDecisionBlock;
        }
        return LEANPopupDecisionAllowNewWindow;
    }

    // Third-party requests without WebKit-recognized link activation remain
    // blocked, including advertising popunders and programmatic redirects.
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
