//
//  LEANSafeAreaDiagnostics.m
//  AniTests
//
//  Layout / safe-area audit, run inside the real app against the live
//  https://ani.pm page on whatever simulator the test job picks (Dynamic
//  Island phone, notch phone, non-notch phone, iPad).
//
//  Architecture contract being verified (see -[LEANWebViewController
//  applyStatusBarOverlay], -[LEANWebViewController viewWillLayoutSubviews] and
//  the appConfig styling keys):
//
//  NATIVE: the shell ships with status-bar overlay OFF
//  (iosEnableOverlayInStatusBar = false, iosTransparentNavBar = false). The web
//  view's top edge sits *below* the system status area, so page content can
//  never be hidden under the status bar, the camera cutout or the system
//  indicators, and the strip the shell exposes is a real, opaque surface
//  rather than a transparent band over page content.
//
//  The inset is derived from the root view's own top safe-area inset, so it is
//  correct on every device class and after rotation — no per-device constants.
//
//  WEB: env(safe-area-inset-*) reported to the page must equal the web view's
//  own safe-area insets. In this architecture the web view does not overlap
//  the system top area, so the page's top inset is 0 and the site's own header
//  renders in the usable area instead of under the camera cutout.
//
//  INTERACTION: nothing in the system strip may swallow taps — the strip the
//  shell draws is visual only.
//
//  Threading: XCTest test methods run on the main thread; everything here is
//  executed inline on main or observed via main-runloop polling + XCTest
//  expectations — the same deadlock-free pattern as the other diagnostics.
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import <UIKit/UIKit.h>
#import "LEANWebViewController.h"

static NSString * const kSafeAreaDiag = @"[SafeAreaDiag]";

@interface LEANSafeAreaDiagnostics : XCTestCase
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) WKWebView *webview;
@property (nonatomic, strong) LEANWebViewController *shell;
@end

@implementation LEANSafeAreaDiagnostics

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

- (LEANWebViewController *)shellForWindow:(UIWindow *)window
{
    if ([window.rootViewController respondsToSelector:@selector(contentViewController)]) {
        UINavigationController *nav = [window.rootViewController valueForKey:@"contentViewController"];
        if ([nav isKindOfClass:[UINavigationController class]] &&
            [nav.topViewController isKindOfClass:[LEANWebViewController class]]) {
            return (LEANWebViewController *)nav.topViewController;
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
        sself.shell = [sself shellForWindow:sself.window];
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

- (void)runJS:(NSString *)js handler:(void (^)(NSString *result, NSError *error))handler
{
    XCTestExpectation *exp = [self expectationWithDescription:@"JS eval completed"];
    [self.webview evaluateJavaScript:js completionHandler:^(id res, NSError *err) {
        if (err) handler([NSString stringWithFormat:@"err:%@", err.localizedDescription], err);
        else if ([res isKindOfClass:[NSString class]]) handler((NSString *)res, nil);
        else if ([res isKindOfClass:[NSNumber class]]) handler([(NSNumber *)res stringValue], nil);
        else handler([NSString stringWithFormat:@"%@", res], nil);
        [exp fulfill];
    }];
    [self waitForExpectations:@[exp] timeout:20];
}

// Bounded window for a Cloudflare managed challenge to resolve into the real
// app shell before the site-specific assertions run.
- (BOOL)waitForAppShellWithTimeout:(NSTimeInterval)timeout
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while ([[NSDate date] timeIntervalSinceDate:deadline] < 0) {
        XCTestExpectation *probe = [self expectationWithDescription:@"app shell probe"];
        __block NSString *r = @"0";
        [self.webview evaluateJavaScript:@"(function(){return !!document.querySelector('meta[name=\"anipm-ad-shell\"]') ? '1' : '0';})()" completionHandler:^(id res, NSError *err) {
            if (res) r = [NSString stringWithFormat:@"%@", res];
            [probe fulfill];
        }];
        [self waitForExpectations:@[probe] timeout:10];
        if ([r isEqualToString:@"1"]) return YES;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:2]];
    }
    return NO;
}

- (NSString *)deviceClassDescription
{
    UIEdgeInsets winInsets = self.window.safeAreaInsets;
    if (winInsets.top >= 50) return @"dynamic-island-phone";
    if (winInsets.top >= 40) return @"notch-phone";
    if (winInsets.top > 0) return @"small-inset-device";
    return @"no-top-inset-device";
}

- (NSString *)describeNativeGeometry
{
    CGRect webFrameInWindow = [self.webview convertRect:self.webview.bounds toView:nil];
    CGRect supFrame = self.webview.superview ? self.webview.superview.frame : CGRectZero;
    UIView *strip = [self.shell valueForKey:@"statusBarBackground"];
    UIScrollView *sv = self.webview.scrollView;
    return [NSString stringWithFormat:
        @"device=%@ window=%@ webviewInWindow=%@ container=%@ strip=%@ webViewSafeAreaInsets=%@ "
        "windowSafeAreaInsets=%@ systemTopInset=%.1f scrollView.contentInset=%@ adjustedContentInset=%@",
        [self deviceClassDescription],
        NSStringFromCGRect(self.window.bounds),
        NSStringFromCGRect(webFrameInWindow),
        NSStringFromCGRect(supFrame),
        strip ? NSStringFromCGRect(strip.frame) : @"(none)",
        NSStringFromUIEdgeInsets(self.webview.safeAreaInsets),
        NSStringFromUIEdgeInsets(self.window.safeAreaInsets),
        self.window.safeAreaInsets.top,
        NSStringFromUIEdgeInsets(sv.contentInset),
        NSStringFromUIEdgeInsets(sv.adjustedContentInset)];
}

// env(safe-area-inset-*) as the PAGE sees it, plus the live viewport meta.
- (void)probeWebSafeAreaWithHandler:(void (^)(NSString *result))handler
{
    NSString *js = @"(function(){"
        "var d = document.createElement('div');"
        "d.style.cssText = 'position:fixed;top:0;left:0;width:0;height:env(safe-area-inset-top,0px);visibility:hidden;pointer-events:none;';"
        "(document.body || document.documentElement).appendChild(d);"
        "var envTop = d.getBoundingClientRect().height;"
        "d.style.height = 'env(safe-area-inset-bottom,0px)';"
        "var envBottom = d.getBoundingClientRect().height;"
        "d.style.height = 'env(safe-area-inset-left,0px)';"
        "var envLeft = d.getBoundingClientRect().height;"
        "d.style.height = 'env(safe-area-inset-right,0px)';"
        "var envRight = d.getBoundingClientRect().height;"
        "d.parentNode.removeChild(d);"
        "var meta = document.querySelector('meta[name=viewport]');"
        "return JSON.stringify({"
        "envTop: envTop, envBottom: envBottom, envLeft: envLeft, envRight: envRight,"
        "meta: meta ? meta.getAttribute('content') : null,"
        "innerW: window.innerWidth, innerH: window.innerHeight,"
        "isAniShell: !!document.querySelector('meta[name=\"anipm-ad-shell\"]')"
        "});"
        "})()";
    [self runJS:js handler:^(NSString *r, NSError *e){ handler(r); }];
}

- (double)doubleFromProbe:(NSString *)probe key:(NSString *)key
{
    NSRange range = [probe rangeOfString:[NSString stringWithFormat:@"\"%@\":", key]];
    if (range.location == NSNotFound) return 0;
    NSScanner *scan = [NSScanner scannerWithString:[probe substringFromIndex:NSMaxRange(range)]];
    double value = 0;
    [scan scanDouble:&value];
    return value;
}

#pragma mark - tests

// Portrait layout: content below the system status area, a real strip surface,
// page-visible env() insets matching the web view, no taps swallowed.
- (void)test_30_layoutKeepsContentClearOfTheSystemTopArea
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);
    XCTAssertNotNil(self.shell, @"the shell view controller must be reachable from the window");
    [self waitForShellSettledWithTimeout:60];

    NSLog(@"%@ native geometry: %@", kSafeAreaDiag, [self describeNativeGeometry]);

    CGFloat topInset = self.window.safeAreaInsets.top;
    CGRect webFrameInWindow = [self.webview convertRect:self.webview.bounds toView:nil];

    // --- the web view starts below the system top area, spanning the rest of
    //     the screen. Not a single hard-coded per-device offset is involved. ---
    XCTAssertEqualWithAccuracy(webFrameInWindow.origin.y, topInset, 0.5,
        @"WKWebView must begin below the status bar / camera cutout (top inset %.1f); got %@",
        topInset, NSStringFromCGRect(webFrameInWindow));
    if (topInset > 0) {
        XCTAssertGreaterThan(webFrameInWindow.origin.y, 0.0,
            @"content must not be laid out under the status bar on a device that has a top inset; got %@",
            NSStringFromCGRect(webFrameInWindow));
    }
    XCTAssertEqualWithAccuracy(webFrameInWindow.origin.x, 0.0, 0.5,
        @"WKWebView must span the full window width; got %@", NSStringFromCGRect(webFrameInWindow));
    XCTAssertGreaterThanOrEqual(CGRectGetMaxY(webFrameInWindow), self.window.bounds.size.height - 1.0,
        @"WKWebView must reach the bottom of the window; got %@", NSStringFromCGRect(webFrameInWindow));

    // --- the exposed system strip is a real, opaque, non-interactive surface:
    //     no transparent band and no blank strip over the page ---
    UIView *strip = [self.shell valueForKey:@"statusBarBackground"];
    XCTAssertNotNil(strip, @"non-overlay mode must draw a status-bar surface instead of leaving a transparent band");
    XCTAssertFalse(strip.userInteractionEnabled, @"the strip is visual only; taps must fall through");
    XCTAssertEqualWithAccuracy(CGColorGetAlpha(strip.backgroundColor.CGColor), 1.0, 0.01,
        @"the status-bar surface must be opaque, not a transparent overlay over page content");
    XCTAssertEqualWithAccuracy(CGRectGetHeight(strip.frame), topInset, 1.0,
        @"the status-bar surface must cover exactly the top safe-area inset");
    XCTAssertEqualWithAccuracy(CGRectGetMinY(strip.frame), 0.0, 0.5);

    // --- no native view may swallow a tap in the strip ---
    CGPoint stripPoint = CGPointMake(CGRectGetMidX(self.window.bounds), MAX(1.0, topInset / 2.0));
    if (topInset > 0 && CGRectContainsPoint(self.window.bounds, stripPoint)) {
        UIView *hit = [self.window hitTest:stripPoint withEvent:nil];
        NSLog(@"%@ native hitTest at window point %@ -> %@", kSafeAreaDiag,
              NSStringFromCGPoint(stripPoint), NSStringFromClass(hit.class));
        XCTAssertFalse([hit isDescendantOfView:strip],
            @"the status-bar surface must not capture touches (hit %@)", NSStringFromClass(hit.class));
        XCTAssertFalse([hit isKindOfClass:[UIControl class]],
            @"a control in the strip would swallow taps meant for the page (hit %@)", NSStringFromClass(hit.class));
    }

    // --- web layer: env(safe-area-inset-*) must equal the web view's insets.
    //     In this architecture the web view does not overlap the system top
    //     area, so the page's own top inset is 0 and the site's header renders
    //     in the usable area. ---
    BOOL onShell = [self waitForAppShellWithTimeout:60];
    __block NSString *probe = nil;
    [self probeWebSafeAreaWithHandler:^(NSString *r){ probe = r; }];
    NSLog(@"%@ web safe-area probe: %@", kSafeAreaDiag, probe);
    XCTAssertTrue([probe hasPrefix:@"{"], @"safe-area probe failed: %@", probe);

    NSRange isShell = [probe rangeOfString:@"\"isAniShell\":true"];
    if (!onShell && isShell.location == NSNotFound) {
        NSLog(@"%@ WARNING: page is not the ani.pm app shell — skipping site-specific web assertions", kSafeAreaDiag);
        return;
    }

    XCTAssertTrue([probe containsString:@"viewport-fit=cover"],
        @"viewport meta lost viewport-fit=cover — the shell's viewport script must merge, not replace: %@", probe);

    double envTop = [self doubleFromProbe:probe key:@"envTop"];
    double envBottom = [self doubleFromProbe:probe key:@"envBottom"];
    XCTAssertEqualWithAccuracy(envTop, self.webview.safeAreaInsets.top, 1.0,
        @"env(safe-area-inset-top)=%.1f must equal the web view's own top inset=%.1f",
        envTop, self.webview.safeAreaInsets.top);
    XCTAssertEqualWithAccuracy(envBottom, self.webview.safeAreaInsets.bottom, 1.0,
        @"env(safe-area-inset-bottom)=%.1f must equal the web view's own bottom inset=%.1f",
        envBottom, self.webview.safeAreaInsets.bottom);
}

// Orientation / rotation invariants. Live rotation cannot be performed in a
// headless CI runner, so this test verifies the invariants any rotation MUST
// preserve in whatever orientation the runner's device is in, on every device
// of the matrix: the inset is derived from the safe area (not a per-device
// constant), the page-visible insets match the web view, and native never
// shrinks the layout viewport behind the page's back.
- (void)test_31_layoutInvariantsHoldInTheCurrentOrientation
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);
    [self waitForShellSettledWithTimeout:60];

    NSLog(@"%@ geometry invariants: %@", kSafeAreaDiag, [self describeNativeGeometry]);

    // The scrollview must never add its own safe-area adjustment: insets belong
    // to the layout (constraint), not to a scroll hack that could double-count
    // after rotation.
    UIScrollView *sv = self.webview.scrollView;
    XCTAssertEqual(sv.contentInsetAdjustmentBehavior,
        UIScrollViewContentInsetAdjustmentNever,
        @"safe-area insets must come from the layout, not scrollview adjustment");
    XCTAssertEqualWithAccuracy(sv.adjustedContentInset.top, 0.0, 0.5,
        @"scrollview top adjustment must be 0 — native must not shrink the layout viewport");
    XCTAssertEqualWithAccuracy(sv.contentInset.top, 0.0, 0.5,
        @"manual contentInset must be 0 outside transient navbar states");

    CGFloat topInset = self.window.safeAreaInsets.top;
    CGRect webFrameInWindow = [self.webview convertRect:self.webview.bounds toView:nil];
    XCTAssertEqualWithAccuracy(webFrameInWindow.origin.y, topInset, 0.5,
        @"WKWebView top must track the safe-area inset in the current orientation; got %@",
        NSStringFromCGRect(webFrameInWindow));
    XCTAssertEqualWithAccuracy(webFrameInWindow.origin.x, 0.0, 0.5,
        @"WKWebView must start at the leading edge in the current orientation");
    XCTAssertGreaterThanOrEqual(CGRectGetMaxY(webFrameInWindow), self.window.bounds.size.height - 1.0,
        @"WKWebView must reach the window bottom in the current orientation");

    // The constraint the layout uses must be the one derived from the safe
    // area, so a rotation re-derives it instead of keeping a stale constant.
    id topGuideObject = [self.shell valueForKey:@"topGuideConstraint"];
    if ([topGuideObject isKindOfClass:[NSLayoutConstraint class]]) {
        NSLayoutConstraint *topGuide = (NSLayoutConstraint *)topGuideObject;
        XCTAssertEqualWithAccuracy(topGuide.constant, topInset, 0.5,
            @"the web view container's top guide must equal the current top safe-area inset");
    }

    __block NSString *probe = nil;
    [self probeWebSafeAreaWithHandler:^(NSString *r){ probe = r; }];
    NSLog(@"%@ current-orientation web probe: %@", kSafeAreaDiag, probe);
    XCTAssertTrue([probe hasPrefix:@"{"], @"probe failed: %@", probe);

    if ([probe rangeOfString:@"\"isAniShell\":true"].location != NSNotFound) {
        double envLeft = [self doubleFromProbe:probe key:@"envLeft"];
        double envRight = [self doubleFromProbe:probe key:@"envRight"];
        XCTAssertEqualWithAccuracy(envLeft, self.webview.safeAreaInsets.left, 1.0,
            @"env(safe-area-inset-left)=%.1f must equal the web view's own left inset=%.1f",
            envLeft, self.webview.safeAreaInsets.left);
        XCTAssertEqualWithAccuracy(envRight, self.webview.safeAreaInsets.right, 1.0,
            @"env(safe-area-inset-right)=%.1f must equal the web view's own right inset=%.1f",
            envRight, self.webview.safeAreaInsets.right);
    }
}

@end
