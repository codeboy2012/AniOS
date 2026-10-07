//
//  LEANScreenTimeDiagnostics.m
//  AniTests
//
//  Screen Time web-usage attribution diagnostics, run inside the real app
//  (same simulator matrix as the other diagnostics suites).
//
//  Contract being verified (see LEANScreenTimeReporter.h for the rationale):
//
//  1. The app adopts Apple's public STWebpageController for its web content
//     with suppressUsageRecording = YES, so embedded ani.pm usage is not
//     recorded as separate *web* usage — app usage (com.ani.pm.ios) continues
//     to be recorded by iOS exactly as before.
//  2. The adoption is gracefully inert on OS builds where the ScreenTime
//     framework is unavailable (all simulators; real devices on iOS 26+).
//  3. The attached system shield view can never intercept touches (hard
//     requirement: media/touch behavior is untouched).
//  4. The user-facing toggle ("App-only Screen Time") persists and detaches /
//     re-attaches the controller without touching the web session.
//
//  Threading: XCTest test methods run on the main thread; main-runloop polling
//  only — the same deadlock-free pattern as the other diagnostics.
//

#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import "LEANScreenTimeReporter.h"

static NSString * const kSTDiag = @"[STAttribution]";

@interface LEANScreenTimeDiagnostics : XCTestCase
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) WKWebView *webview;
@end

@implementation LEANScreenTimeDiagnostics

#pragma mark - helpers

- (BOOL)screenTimeFrameworkAvailable
{
    return NSClassFromString(@"STWebpageController") != nil;
}

- (UIWindow *)keyWindow
{
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            UIWindowScene *ws = (UIWindowScene *)scene;
            if (ws.keyWindow) return ws.keyWindow;
            for (UIWindow *w in ws.windows) if (w.isKeyWindow) return w;
        }
    }
    return nil;
}

- (WKWebView *)firstWebviewInViewHierarchy:(UIView *)root
{
    if (root == nil) return nil;
    if ([root isKindOfClass:NSClassFromString(@"WKWebView")] && CGRectGetWidth(root.frame) > 10) {
        return (WKWebView *)root;
    }
    for (UIView *sub in root.subviews) {
        WKWebView *found = [self firstWebviewInViewHierarchy:sub];
        if (found) return found;
    }
    return nil;
}

- (void)waitUntil:(BOOL (^)(void))condition timeout:(NSTimeInterval)timeout fulfill:(XCTestExpectation *)exp
{
    if (condition()) { [exp fulfill]; return; }
    if (timeout <= 0) { [exp fulfill]; return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self waitUntil:condition timeout:timeout - 0.25 fulfill:exp];
    });
}

- (void)waitForWebviewWithTimeout:(NSTimeInterval)timeout
{
    XCTestExpectation *exp = [self expectationWithDescription:@"webview appeared"];
    __weak typeof(self) wself = self;
    [self waitUntil:^BOOL{
        __strong typeof(wself) sself = wself;
        if (!sself) return YES;
        sself.window = [sself keyWindow];
        sself.webview = [sself firstWebviewInViewHierarchy:sself.window] ?: [sself firstWebviewInViewHierarchy:sself.window.rootViewController.view];
        return sself.webview != nil;
    } timeout:timeout fulfill:exp];
    [self waitForExpectations:@[exp] timeout:timeout + 5];
}

- (void)tearDown
{
    // Always leave the user preference in the privacy-friendly default so the
    // suite is order-independent, and restore the live shell's shield (tests
    // above detached it to exercise lifecycle edges).
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"LEANScreenTimeAttributionAdoptionEnabled"];
    LEANScreenTimeReporter *rep = [LEANScreenTimeReporter sharedReporter];
    [rep setAttributionAdoptionEnabled:YES];
    UIView *rootView = [self keyWindow].rootViewController.view;
    if (rootView) [rep attachToWebView:rootView];
    [super tearDown];
}

#pragma mark - tests

// Adoption contract: attach lifecycle, suppression invariant, idempotence,
// and the no-op path where the ScreenTime framework is unavailable.
- (void)test_60_screenTimeAdoptionLifecycle
{
    LEANScreenTimeReporter *rep = [LEANScreenTimeReporter sharedReporter];
    XCTAssertNotNil(rep);

    BOOL available = [self screenTimeFrameworkAvailable];
    NSLog(@"%@ ScreenTime framework available: %@", kSTDiag, available ? @"YES" : @"NO (simulator/pre-26)");

    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"LEANScreenTimeAttributionAdoptionEnabled"];
    // Fresh-install default must be the privacy-friendly adoption = ON.
    XCTAssertTrue(rep.attributionAdoptionEnabled, @"default adoption must be YES");

    [rep detach];
    XCTAssertFalse(rep.isManagingWebpageController, @"fresh state starts detached");

    UIView *scratch = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 500)];
    [rep attachToWebView:scratch];

    if (available) {
        XCTAssertTrue(rep.isManagingWebpageController, @"controller must be attached when the framework is available");
        XCTAssertTrue(rep.usageRecordingSuppressed, @"suppressUsageRecording must be YES — this is the attribution fix");

        // Idempotent: re-attach must not duplicate the shield view.
        NSUInteger before = scratch.subviews.count;
        [rep attachToWebView:scratch];
        XCTAssertEqual(scratch.subviews.count, before, @"re-attach must be idempotent");

        UIView *shield = scratch.subviews.lastObject;
        XCTAssertNotNil(shield);
        XCTAssertFalse(shield.userInteractionEnabled, @"shield must never intercept touches");
        XCTAssertFalse(shield.isAccessibilityElement, @"shield must not take accessibility focus");

        // Constraints pin the shield to the container.
        XCTAssertEqual(shield.superview, scratch);
        BOOL pinned = NO;
        for (NSLayoutConstraint *c in scratch.constraints) {
            if ((c.firstItem == shield || c.secondItem == shield)) { pinned = YES; break; }
        }
        XCTAssertTrue(pinned, @"shield must be pinned with Auto Layout (frame would be 0x0 pre-layout)");

        [rep detach];
        XCTAssertFalse(rep.isManagingWebpageController);
        XCTAssertEqual(scratch.subviews.count, 0, @"detach must remove the shield");
    } else {
        // Inert no-op on OS builds without the ScreenTime framework.
        XCTAssertFalse(rep.isManagingWebpageController, @"no controller where the framework is absent");
        XCTAssertFalse(rep.usageRecordingSuppressed);
        XCTAssertEqual(scratch.subviews.count, 0, @"no shield may be added where the framework is absent");
    }
}

// URL reporting contract + the user toggle round-trip (persists + detaches).
- (void)test_61_screenTimeURLSyncAndToggle
{
    LEANScreenTimeReporter *rep = [LEANScreenTimeReporter sharedReporter];
    [rep setAttributionAdoptionEnabled:YES];

    UIView *scratch = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 500)];
    [rep attachToWebView:scratch];

    BOOL available = [self screenTimeFrameworkAvailable];

    NSURL *u1 = [NSURL URLWithString:@"https://ani.pm/"];
    NSURL *u2 = [NSURL URLWithString:@"https://ani.pm/watch/some-title"];
    [rep updateURL:u1];
    [rep updateURL:u2];

    if (available) {
        XCTAssertTrue(rep.isManagingWebpageController);
        XCTAssertEqualObjects(rep.reportedURL, u2, @"reported URL must track main-frame commits");

        [rep updateURL:nil];
        XCTAssertNil(rep.reportedURL, @"failed/cancelled navigations must clear the reported URL");
    } else {
        XCTAssertFalse(rep.isManagingWebpageController);
        XCTAssertNil(rep.reportedURL);
    }

    // Toggle OFF: detach (no crash, no session impact) + persistence.
    [rep setAttributionAdoptionEnabled:NO];
    XCTAssertFalse(rep.attributionAdoptionEnabled);
    XCTAssertFalse(rep.isManagingWebpageController);
    XCTAssertEqual([NSUserDefaults.standardUserDefaults boolForKey:@"LEANScreenTimeAttributionAdoptionEnabled"], NO);

    // Toggle ON again: next attach works.
    [rep setAttributionAdoptionEnabled:YES];
    [rep attachToWebView:scratch];
    if (available) {
        XCTAssertTrue(rep.isManagingWebpageController, @"re-enabling adoption must allow re-attach");
        XCTAssertTrue(rep.usageRecordingSuppressed);
    }
}

// Live shell wiring: the running app must have the reporter attached to its
// root view, and the shield must not sit in front of the web content's touch
// path. Structurally verified only where the framework exists; on simulators
// the no-op path is asserted instead.
- (void)test_62_screenTimeLiveShellWiring
{
    [self waitForWebviewWithTimeout:60];
    XCTAssertNotNil(self.webview, @"live webview must exist");

    LEANScreenTimeReporter *rep = [LEANScreenTimeReporter sharedReporter];
    [rep setAttributionAdoptionEnabled:YES];
    [rep applicationDidBecomeActive]; // re-assert suppression like real activation cycles

    BOOL available = [self screenTimeFrameworkAvailable];

    if (available) {
        XCTAssertTrue(rep.isManagingWebpageController, @"attached by the shell at viewDidLoad");
        XCTAssertTrue(rep.usageRecordingSuppressed, @"suppression must be active in the live app");

        // Touch passthrough: the shield never intercepts; verify the hit test
        // at the webview center reaches the web content, not an overlay.
        UIView *hit = [self.window hitTest:[self.webview convertPoint:CGPointMake(CGRectGetMidX(self.webview.bounds), CGRectGetMidY(self.webview.bounds)) toView:nil] withEvent:nil];
        NSLog(@"%@ center hit-test: %@", kSTDiag, hit ? NSStringFromClass([hit class]) : @"nil");
        XCTAssertNotNil(hit);
        BOOL reachesWebContent = NO;
        UIView *cur = hit;
        while (cur) {
            if (cur == self.webview) { reachesWebContent = YES; break; }
            cur = cur.superview;
        }
        XCTAssertTrue(reachesWebContent, @"center touch must reach the webview, not an overlay");
    } else {
        XCTAssertFalse(rep.isManagingWebpageController, @"no-op path: nothing attached on this OS build");
    }
}

@end
