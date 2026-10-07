//
//  LEANContentBlockerDiagnostics.m
//  AniTests
//
//  Unit tests for the privacy systems. LEANPopupGuard and the allowlist are
//  policy-only (no WKWebView needed). The bundled rule JSON resources are
//  validated structurally (both exist, parse, and use only domain-targeted
//  blocks), which is what protects playback: the guard against catch-all
//  blocking is here, not a hope.
//

#import <XCTest/XCTest.h>
#import "LEANPopupGuard.h"
#import "LEANContentBlocker.h"

@interface LEANContentBlockerDiagnostics : XCTestCase
@end

@implementation LEANContentBlockerDiagnostics

- (void)setUp
{
    [super setUp];
    [[LEANPopupGuard shared] reset];
}

- (void)tearDown
{
    [[LEANPopupGuard shared] reset];
    [super tearDown];
}

// Bundle-resources sanity: three rule JSONs present, valid, and every rule
// is domain-targeted (no catch-all blocks that could take out the player).
- (void)test_50_ruleResourcesAreValidAndTargeted
{
    for (NSString *category in @[@"ads", @"trackers", @"popups"]) {
        NSURL *file = [[NSBundle mainBundle] URLForResource:[NSString stringWithFormat:@"blocker-%@", category]
                                              withExtension:@"json"];
        XCTAssertNotNil(file, @"missing bundle resource blocker-%@.json", category);
        NSData *data = [NSData dataWithContentsOfURL:file];
        XCTAssertNotNil(data, @"unreadable resource blocker-%@.json", category);

        NSError *jsonError = nil;
        NSArray *rules = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
        XCTAssertNil(jsonError, @"blocker-%@.json is not valid JSON: %@", category, jsonError);
        XCTAssertTrue(rules.count > 0, @"no rules in blocker-%@.json", category);

        for (NSDictionary *rule in rules) {
            XCTAssertTrue([rule isKindOfClass:[NSDictionary class]], @"rule must be an object");
            NSDictionary *trigger = rule[@"trigger"];
            NSDictionary *action = rule[@"action"];
            XCTAssertNotNil(trigger, @"missing trigger");
            XCTAssertNotNil(action, @"missing action");
            NSString *filter = trigger[@"url-filter"];
            XCTAssertNotNil(filter, @"missing url-filter");
            XCTAssertNotNil(action[@"type"], @"missing action type");
            BOOL hasIf = [trigger[@"if-domain"] isKindOfClass:[NSArray class]] && [(NSArray *)trigger[@"if-domain"] count] > 0;
            BOOL hasUnless = [trigger[@"unless-domain"] isKindOfClass:[NSArray class]] && [(NSArray *)trigger[@"unless-domain"] count] > 0;
            XCTAssertTrue(hasIf || hasUnless,
                @"rule in blocker-%@.json lacks if-domain/unless-domain: %@", category, rule);
        }
    }
}

// First-party and player hosts must be allowlisted; everything else not.
- (void)test_51_allowlist
{
    XCTAssertTrue([LEANContentBlocker isAllowlistedPlaybackOrFirstPartyURL:[NSURL URLWithString:@"https://ani.pm/api/anime/1"]]);
    XCTAssertTrue([LEANContentBlocker isAllowlistedPlaybackOrFirstPartyURL:[NSURL URLWithString:@"https://ani.pm/media/1.mp4"]]);
    XCTAssertTrue([LEANContentBlocker isAllowlistedPlaybackOrFirstPartyURL:[NSURL URLWithString:@"https://embed.settlar.io/player?x=1"]]);
    XCTAssertTrue([LEANContentBlocker isAllowlistedPlaybackOrFirstPartyURL:[NSURL URLWithString:@"https://v2.settlar.io/a.js"]]);
    XCTAssertFalse([LEANContentBlocker isAllowlistedPlaybackOrFirstPartyURL:[NSURL URLWithString:@"https://evil.example.com/x.js"]]);
    XCTAssertFalse([LEANContentBlocker isAllowlistedPlaybackOrFirstPartyURL:[NSURL URLWithString:@"https://ani.pm.evil.com"]]);
    XCTAssertFalse([LEANContentBlocker isAllowlistedPlaybackOrFirstPartyURL:nil]);
}

// Policy matrix: user-intent window.open is allowed; script popup is
// allowed once then blocked; first-party script popup redirects in page.
- (void)test_52_popupPolicyMatrix
{
    NSURL *thirdParty = [NSURL URLWithString:@"https://ads.example.com/popup"];
    NSURL *firstParty = [NSURL URLWithString:@"https://ani.pm/watch/1"];

    // User tap on a target=_blank link: allow (legitimate navigation).
    XCTAssertEqual([[LEANPopupGuard shared] decisionForRequestURL:thirdParty isUserGesture:YES initiatorURL:[NSURL URLWithString:@"https://ani.pm/"]],
                   LEANPopupDecisionAllowNewWindow);

    // Script-initiated first pop-up attempt: allow once (some flows use
    // window.open legitimately), then blocked by rate limit.
    XCTAssertEqual([[LEANPopupGuard shared] decisionForRequestURL:thirdParty isUserGesture:NO initiatorURL:[NSURL URLWithString:@"https://ani.pm/"]],
                   LEANPopupDecisionAllowNewWindow);
    [[LEANPopupGuard shared] recordDecision:LEANPopupDecisionBlock forRequestURL:thirdParty];
    XCTAssertEqual([[LEANPopupGuard shared] decisionForRequestURL:thirdParty isUserGesture:NO initiatorURL:nil],
                   LEANPopupDecisionBlock,
                   @"subsequent script popups must be blocked within the rolling window");

    // First-party script popups redirect into the page, never stack windows.
    XCTAssertEqual([[LEANPopupGuard shared] decisionForRequestURL:firstParty isUserGesture:NO initiatorURL:nil],
                   LEANPopupDecisionRedirectInPage);
    XCTAssertEqual([[LEANPopupGuard shared] decisionForRequestURL:firstParty isUserGesture:YES initiatorURL:nil],
                   LEANPopupDecisionAllowNewWindow);
}

// Loop protection: after enough blocked attempts, script popups are muted
// even for the first-attempt-in-window path.
- (void)test_53_popupLoopCooldown
{
    NSURL *thirdParty = [NSURL URLWithString:@"https://ads.example.com/popup"];
    LEANPopupGuard *guard = [LEANPopupGuard shared];

    // Burn the rolling window allowance.
    XCTAssertEqual([guard decisionForRequestURL:thirdParty isUserGesture:NO initiatorURL:nil],
                   LEANPopupDecisionAllowNewWindow);
    [guard recordDecision:LEANPopupDecisionBlock forRequestURL:thirdParty];

    for (int i = 0; i < 8; i++) {
        XCTAssertEqual([guard decisionForRequestURL:thirdParty isUserGesture:NO initiatorURL:nil],
                       LEANPopupDecisionBlock);
        [guard recordDecision:LEANPopupDecisionBlock forRequestURL:thirdParty];
    }
    // After cooldown trigger, even a fresh "unlimited" window attempts stays muted.
    XCTAssertEqual([guard decisionForRequestURL:[NSURL URLWithString:@"https://other.example.com/x"] isUserGesture:NO initiatorURL:nil],
                   LEANPopupDecisionBlock,
                   @"cooldown must mute further script popup creation");
    XCTAssertTrue([guard popupsBlockedTotal] >= 9);
}

// Settings round-trip through persisted defaults.
- (void)test_54_settingsRoundTrip
{
    LEANContentBlocker *b = [LEANContentBlocker shared];
    BOOL ads = [b adsEnabled], trackers = [b trackersEnabled], popups = [b popupsEnabled];

    [b setAdsEnabled:NO];
    XCTAssertFalse([b adsEnabled]);
    [b setAdsEnabled:YES];
    XCTAssertTrue([b adsEnabled]);

    [b setTrackersEnabled:NO];
    XCTAssertFalse([b trackersEnabled]);
    [b setTrackersEnabled:YES];
    XCTAssertTrue([b trackersEnabled]);

    [b setPopupsEnabled:NO];
    XCTAssertFalse([b popupsEnabled]);
    [b setPopupsEnabled:YES];
    XCTAssertTrue([b popupsEnabled]);

    // restore original values to keep other tests deterministic
    [b setAdsEnabled:ads];
    [b setTrackersEnabled:trackers];
    [b setPopupsEnabled:popups];
}

@end
