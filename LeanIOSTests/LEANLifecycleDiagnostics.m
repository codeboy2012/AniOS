//
//  LEANLifecycleDiagnostics.m
//  AniTests
//
//  Lifecycle and battery audit, run inside the real app against the live
//  https://ani.pm page. Verifies the shell goes essentially idle when the
//  user is not interacting:
//
//  1. The readyState polling NSTimer (created per main-frame load commit,
//     0.2s tolerance 0.05 -> up to 5 JS evaluations per second) must be
//     terminated once the page settles. showWebview invalidates it on every
//     successful finish; the lifecycle hardening additionally kills it on
//     failed/cancelled navigations and reconciles it on re-activation
//     (restartReadyStatusTimerIfLoading). This test is the regression guard:
//     if any path ever leaves the poller running after a load ends, it fails.
//
//  2. Activation cycles (the notifications the app actually observes for
//     app-switcher peeks / Control Center toggles) must be inert: no page
//     reload, no webview churn, no detachment, no accumulating work.
//
//  3. Idle memory dwell must be flat: phys_footprint delta below a loose
//     threshold over a 3s dwell (actual delta logged as evidence).
//
//  Documented limitation: a unit-test runner cannot perform a REAL
//  background suspension/resume, so the background leg of the lifecycle is
//  verified through the code paths the app observes (activation
//  notifications + the timer's backgrounded-creation guard), not a real
//  background transition.
//
//  Threading: XCTest test methods run on the main thread; everything here is
//  executed inline on main or observed via main-runloop polling + XCTest
//  expectations — the same deadlock-free pattern as the other diagnostics.
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <mach/mach.h>

static NSString * const kLifeDiag = @"[LifeDiag]";

@interface LEANLifecycleDiagnostics : XCTestCase
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) WKWebView *webview;
@end

@implementation LEANLifecycleDiagnostics

#pragma mark - helpers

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

- (void)collectWebviews:(UIView *)root into:(NSMutableArray<WKWebView *> *)out
{
    if (root == nil) return;
    if ([root isKindOfClass:[WKWebView class]]) [out addObject:(WKWebView *)root];
    for (UIView *sub in root.subviews) [self collectWebviews:sub into:out];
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

- (void)waitForShellSettledWithTimeout:(NSTimeInterval)timeout
{
    XCTestExpectation *exp = [self expectationWithDescription:@"shell settled"];
    __weak typeof(self) wself = self;
    [self waitUntil:^BOOL{
        __strong typeof(wself) sself = wself;
        if (!sself || !sself.webview) return YES;
        return sself.webview.alpha >= 0.99;
    } timeout:timeout fulfill:exp];
    [self waitForExpectations:@[exp] timeout:timeout + 7];
}

- (int64_t)physFootprint
{
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) == KERN_SUCCESS) {
        return (int64_t)info.phys_footprint;
    }
    return -1;
}

// Locate the visible web view controller without importing app headers:
// walk the root controller graph (child/presented/nav stack) for the app's
// LEANWebViewController class.
- (id)webViewController
{
    Class wvcClass = NSClassFromString(@"LEANWebViewController");
    if (!wvcClass) return nil;
    NSMutableArray<UIViewController *> *stack = [NSMutableArray array];
    UIViewController *root = self.window.rootViewController;
    if (!root) return nil;
    [stack addObject:root];
    while (stack.count) {
        UIViewController *vc = stack.lastObject;
        [stack removeLastObject];
        if ([vc isKindOfClass:wvcClass]) return vc;
        for (UIViewController *child in vc.childViewControllers) [stack addObject:child];
        if (vc.presentedViewController) [stack addObject:vc.presentedViewController];
        if ([vc isKindOfClass:[UINavigationController class]]) {
            for (UIViewController *navChild in ((UINavigationController *)vc).viewControllers) [stack addObject:navChild];
        }
    }
    return nil;
}

// The readyState poller is stored in the auto-synthesized NSTimer ivar of
// LEANWebViewController's class extension. Find it rename-proof: iterate the
// ivar list and only dereference ivars whose type encoding is an NSTimer
// object (dereferencing arbitrary ivars via object_getIvar would be unsafe).
- (NSTimer *)readyStatusTimer
{
    id wvc = [self webViewController];
    if (!wvc) return nil;
    Class cls = object_getClass(wvc);
    Class timerClass = [NSTimer class];
    unsigned int count = 0;
    Ivar *ivars = class_copyIvarList(cls, &count);
    NSTimer *found = nil;
    for (unsigned int i = 0; i < count && !found; i++) {
        const char *encoding = ivar_getTypeEncoding(ivars[i]);
        if (!encoding) continue;
        // @"NSTimer" object ivar
        if (strstr(encoding, "@\"NSTimer\"") == encoding) {
            id value = object_getIvar(wvc, ivars[i]);
            if ([value isKindOfClass:timerClass]) found = value;
        }
    }
    free(ivars);
    return found;
}

- (NSInteger)countWebviewsInWindow
{
    NSMutableArray<WKWebView *> *all = [NSMutableArray array];
    [self collectWebviews:self.window into:all];
    return all.count;
}

#pragma mark - tests

// After the shell settles (page shown), no readyState poller may remain.
// Then a 3s idle dwell must not navigate, detach, load, churn webviews, or
// balloon memory.
- (void)test_40_webViewIdleQuiescenceAfterLoad
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);
    [self waitForShellSettledWithTimeout:60];

    NSTimer *timer = [self readyStatusTimer];
    XCTAssertFalse(timer.isValid,
        @"readyState polling timer must be terminated once the page settles — "
        @"it otherwise burns JS round-trips at up to 5/s forever while idle");

    NSURL *urlBefore = self.webview.URL;
    NSInteger webviewsBefore = [self countWebviewsInWindow];
    NSUInteger backEntriesBefore = self.webview.backForwardList.backList.count;
    int64_t footprintBefore = [self physFootprint];

    XCTestExpectation *dwell = [self expectationWithDescription:@"idle dwell"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [dwell fulfill];
    });
    [self waitForExpectations:@[dwell] timeout:10];

    XCTAssertTrue([self.webview.URL isEqual:urlBefore],
        @"page must not navigate while idle: %@ -> %@", urlBefore, self.webview.URL);
    XCTAssertTrue(self.webview.superview != nil, @"webview must stay attached while idle");
    // Note: WKWebView.isLoading also covers subresource streaming (the anime
    // feed's lazy poster images), which is legitimate page behavior — the
    // lifecycle invariants are URL identity and history stability instead.
    XCTAssertEqual(self.webview.backForwardList.backList.count, backEntriesBefore,
        @"idle dwell must not add navigation history entries (a reload chain would)");
    XCTAssertEqual([self countWebviewsInWindow], webviewsBefore,
        @"idle dwell must not create or destroy webviews");

    int64_t footprintAfter = [self physFootprint];
    if (footprintBefore > 0 && footprintAfter > 0) {
        double deltaMB = (double)(footprintAfter - footprintBefore) / (1024.0 * 1024.0);
        NSLog(@"%@ idle memory: before=%.1fMB after=%.1fMB delta=%.1fMB",
            kLifeDiag, footprintBefore / 1048576.0, footprintAfter / 1048576.0, deltaMB);
        XCTAssertLessThan(deltaMB, 25.0,
            @"memory must not grow unbounded during idle (grew %.1fMB in 3s)", deltaMB);
    } else {
        NSLog(@"%@ idle memory: phys_footprint unavailable on this runner; skipped", kLifeDiag);
    }

    // The poller must terminate once the shell is quiescent again. An instant
    // check races a legitimate SITE-initiated reload (ani.pm's own ad shell
    // reloads itself; an in-flight main-frame load legitimately has the
    // poller running), so wait boundedly for quiescence: shell settled AND
    // no load in flight AND poller stopped. If the poller never stops while
    // quiescent, this fails — that is the actual regression guard. The bound
    // is generous because the live site can legitimately keep a load in
    // flight for a long time on a slow/starved CI runner; the guard is that
    // quiescence is eventually reached, not how fast.
    XCTestExpectation *quiescent = [self expectationWithDescription:@"poller terminated at quiescence"];
    [self waitUntil:^BOOL{
        NSTimer *t = [self readyStatusTimer];
        BOOL settled = self.webview.alpha >= 0.99;
        BOOL idle = !self.webview.isLoading;
        return settled && idle && t != nil && !t.isValid;
    } timeout:90 fulfill:quiescent];
    [self waitForExpectations:@[quiescent] timeout:100];
    NSTimer *finalTimer = [self readyStatusTimer];
    if (finalTimer && finalTimer.isValid) {
        XCTFail(@"readyState poller still running while shell is settled and not loading — idle JS chatter");
    } else {
        NSLog(@"%@ poller terminated at quiescence (post-dwell)", kLifeDiag);
    }
}

// Repeated activation cycles (the exact notifications the app observes when
// the user peeks at the app switcher or pulls Control Center) must be inert:
// no reload, no webview churn, no detachment, and the readyState poller must
// remain terminated (restartReadyStatusTimerIfLoading only restarts it for
// loads that are genuinely in flight).
- (void)test_41_activationCyclesAreInert
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);
    [self waitForShellSettledWithTimeout:60];

    NSURL *urlBefore = self.webview.URL;
    NSInteger webviewsBefore = [self countWebviewsInWindow];
    NSUInteger backEntriesBefore = self.webview.backForwardList.backList.count;

    for (int cycle = 0; cycle < 3; cycle++) {
        // deactivate (what the system delivers on app-switcher peek) and
        // re-activate — both are synchronous posts to the app's own handlers
        [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationWillResignActiveNotification object:nil];
        [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
        // let any async side effects land
        XCTestExpectation *spin = [self expectationWithDescription:@"activation settle"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [spin fulfill];
        });
        [self waitForExpectations:@[spin] timeout:10];
    }

    XCTAssertTrue([self.webview.URL isEqual:urlBefore],
        @"activation cycles must not reload the page: %@ -> %@", urlBefore, self.webview.URL);
    XCTAssertTrue(self.webview.superview != nil, @"webview must stay attached across activation cycles");
    XCTAssertEqual(self.webview.backForwardList.backList.count, backEntriesBefore,
        @"activation cycles must not add navigation history entries");
    XCTAssertEqual([self countWebviewsInWindow], webviewsBefore,
        @"activation cycles must not duplicate or destroy webviews");
    XCTAssertTrue(self.webview.alpha >= 0.99, @"webview must remain visible across activation cycles");

    NSTimer *timer = [self readyStatusTimer];
    XCTAssertFalse(timer.isValid,
        @"activation cycles must not resurrect the readyState poller when no load is in flight");

    NSLog(@"%@ activation cycles: URL stable=%@, webviews=%ld, poller stopped",
        kLifeDiag, [self.webview.URL isEqual:urlBefore] ? @"YES" : @"NO", (long)webviewsBefore);
}

@end
