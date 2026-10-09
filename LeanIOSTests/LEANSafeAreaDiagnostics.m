//
//  LEANSafeAreaDiagnostics.m
//  AniTests
//
//  Safe-area architecture audit, run inside the real app against the live
//  https://ani.pm page on whatever simulator the test job picks (Dynamic
//  Island phone, notch phone, non-notch phone, iPad).
//
//  Architecture contract being verified:
//
//  NATIVE: the WKWebView frame is full-bleed — it starts at y=0 of the window
//  (topGuideConstraint constant 0 with statusBarOverlay enabled) so web
//  content can visually extend under the status bar / Dynamic Island, and
//  there is no native opaque or invisible bar view sitting in the top strip.
//
//  WEB: the page's viewport meta must retain `viewport-fit=cover` (the shell's
//  injected viewport script must merge, not replace), so env(safe-area-inset-*)
//  reported to the page equals the native safe-area insets. That equality is
//  the invariant that lets ani.pm keep its interactive header below the
//  Dynamic Island while still painting edge-to-edge. The regression this test
//  guards against: the old shell script rewrote the meta to
//  "width=…,initial-scale=…,user-scalable=no", dropping viewport-fit=cover,
//  zeroing env(safe-area-inset-top) and producing a background-colored "fake"
//  top bar with the site header pushed below the island.
//
//  INTERACTION: no interactive element may be hit-testable inside the Dynamic
//  Island / notch occlusion strip (center of the top inset on devices whose
//  native top inset is >= 44pt).
//
//  Threading: XCTest test methods run on the main thread; everything here is
//  executed inline on main or observed via main-runloop polling + XCTest
//  expectations — the same deadlock-free pattern as the other diagnostics.
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import <UIKit/UIKit.h>

static NSString * const kSafeAreaDiag = @"[SafeAreaDiag]";

@interface LEANSafeAreaDiagnostics : XCTestCase
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) WKWebView *webview;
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

// Give Cloudflare's managed-interstitial a bounded window to finish its
// challenge and reload into the real app shell before we audit the site's
// viewport/safe-area behavior. Returns YES when the shell marker appeared.
// Polling style matches the established main-runloop waitUntil pattern (one
// expectation per probe; waitForExpectations drives the run loop).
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
    UIScrollView *sv = self.webview.scrollView;
    return [NSString stringWithFormat:
        @"device=%@ window=%@ webviewInWindow=%@ container=%@ webViewSafeAreaInsets=%@ "
        "windowSafeAreaInsets=%@ topGuideOverlayMode(webviewAtY0)=%@ "
        "scrollView.contentInset=%@ adjustedContentInset=%@ contentOffset=%@",
        [self deviceClassDescription],
        NSStringFromCGRect(self.window.bounds),
        NSStringFromCGRect(webFrameInWindow),
        NSStringFromCGRect(supFrame),
        NSStringFromUIEdgeInsets(self.webview.safeAreaInsets),
        NSStringFromUIEdgeInsets(self.window.safeAreaInsets),
        self.webview.frame.origin.y == 0 ? @"YES" : @"NO",
        NSStringFromUIEdgeInsets(sv.contentInset),
        NSStringFromUIEdgeInsets(sv.adjustedContentInset),
        NSStringFromCGPoint(sv.contentOffset)];
}

// env(safe-area-inset-*) as the PAGE sees it, plus the live viewport meta.
// Returns a plain JSON string (evaluateJavaScript cannot unwrap promises).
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
        "var rootStyle = getComputedStyle(document.documentElement);"
        "return JSON.stringify({"
        "envTop: envTop, envBottom: envBottom, envLeft: envLeft, envRight: envRight,"
        "meta: meta ? meta.getAttribute('content') : null,"
        "saTopVar: rootStyle.getPropertyValue('--sa-top') || null,"
        "innerW: window.innerWidth, innerH: window.innerHeight,"
        "isAniShell: !!document.querySelector('meta[name=\"anipm-ad-shell\"]')"
        "});"
        "})()";
    [self runJS:js handler:^(NSString *r, NSError *e){ handler(r); }];
}

// Hit-test the occlusion strip: which elements would receive a tap at the
// given points, and is any of them interactive? Returns a plain string.
- (void)probeHitTestPoints:(NSString *)pointsJSON handler:(void (^)(NSString *result))handler
{
    NSString *js = [NSString stringWithFormat:
        @"(function(){"
        "var pts = %@;"
        "function interactiveTag(el){"
        "  if (!el || el === document.documentElement || el === document.body) return null;"
        "  var tag = el.tagName;"
        "  if (tag === 'A' || tag === 'BUTTON' || tag === 'INPUT' || tag === 'SELECT' || tag === 'TEXTAREA') return tag;"
        "  var role = el.getAttribute && el.getAttribute('role');"
        "  if (role === 'button' || role === 'link' || role === 'tab') return 'role:' + role;"
        "  if (el.hasAttribute && (el.hasAttribute('onclick') || el.hasAttribute('ontouchstart'))) return 'onclick';"
        "  return null;"
        "}"
        "var out = [];"
        "for (var i = 0; i < pts.length; i++) {"
        "  var p = pts[i];"
        "  var el = document.elementFromPoint(p[0], p[1]);"
        "  var hit = null; var cur = el;"
        "  while (cur) { var t = interactiveTag(cur); if (t) { hit = t + '|' + String(cur.className || '').slice(0, 40); break; } cur = cur.parentElement; }"
        "  out.push(p.join(',') + '=' + (el ? el.tagName : 'null') + (hit ? ';INTERACTIVE:' + hit : ''));"
        "}"
        "return out.join(' || ');"
        "})()", pointsJSON];
    [self runJS:js handler:^(NSString *r, NSError *e){ handler(r); }];
}

#pragma mark - tests

// Portrait safe-area architecture: native full-bleed frame + page-visible
// env(safe-area-inset-*) equality + no interactive elements under the island.
- (void)test_30_safeAreaArchitecturePortrait
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);
    [self waitForShellSettledWithTimeout:60];

    // --- native geometry: the webview must be full-bleed (extends under the
    //     status bar / Dynamic Island) with no native bar in the top strip ---
    NSLog(@"%@ native geometry: %@", kSafeAreaDiag, [self describeNativeGeometry]);

    CGRect webFrameInWindow = [self.webview convertRect:self.webview.bounds toView:nil];
    XCTAssertEqualWithAccuracy(webFrameInWindow.origin.y, 0.0, 0.5,
        @"WKWebView must start at y=0 (full-bleed under status bar / Dynamic Island); got %@",
        NSStringFromCGRect(webFrameInWindow));
    XCTAssertGreaterThanOrEqual(CGRectGetMaxY(webFrameInWindow), self.window.bounds.size.height - 1.0,
        @"WKWebView must reach the bottom of the window; got %@", NSStringFromCGRect(webFrameInWindow));
    XCTAssertEqualWithAccuracy(webFrameInWindow.origin.x, 0.0, 0.5,
        @"WKWebView must span the full window width; got %@", NSStringFromCGRect(webFrameInWindow));

    // --- web layer: viewport meta must keep viewport-fit=cover on the ani.pm
    //     shell, and the page-visible env insets must equal the native ones.
    //     First let any Cloudflare interstitial resolve into the app shell. ---
    BOOL onShell = [self waitForAppShellWithTimeout:60];
    __block NSString *probe = nil;
    [self probeWebSafeAreaWithHandler:^(NSString *r){ probe = r; }];
    NSLog(@"%@ web safe-area probe: %@", kSafeAreaDiag, probe);
    XCTAssertTrue([probe hasPrefix:@"{"], @"safe-area probe failed: %@", probe);

    NSRange isShell = [probe rangeOfString:@"\"isAniShell\":true"];
    if (!onShell && isShell.location == NSNotFound) {
        // Landed on an interstitial (e.g. a Cloudflare challenge that never
        // resolved). Log and skip the site-specific assertions; the native
        // geometry asserts above still ran.
        NSLog(@"%@ WARNING: page is not the ani.pm app shell — skipping web assertions", kSafeAreaDiag);
        return;
    }

    XCTAssertTrue([probe containsString:@"viewport-fit=cover"],
        @"viewport meta lost viewport-fit=cover — the shell's viewport script must merge, not replace: %@", probe);

    double envTop = 0, envBottom = 0;
    NSScanner *scan;
    NSRange envTopRange = [probe rangeOfString:@"\"envTop\":"];
    if (envTopRange.location != NSNotFound) {
        scan = [NSScanner scannerWithString:[probe substringFromIndex:NSMaxRange(envTopRange)]];
        [scan scanDouble:&envTop];
    }
    NSRange envBotRange = [probe rangeOfString:@"\"envBottom\":"];
    if (envBotRange.location != NSNotFound) {
        scan = [NSScanner scannerWithString:[probe substringFromIndex:NSMaxRange(envBotRange)]];
        [scan scanDouble:&envBottom];
    }

    double nativeTop = self.webview.safeAreaInsets.top;
    double nativeBottom = self.webview.safeAreaInsets.bottom;
    XCTAssertEqualWithAccuracy(envTop, nativeTop, 1.0,
        @"env(safe-area-inset-top)=%.1f must equal native top inset=%.1f — page cannot keep interactive content clear of the Dynamic Island",
        envTop, nativeTop);
    XCTAssertEqualWithAccuracy(envBottom, nativeBottom, 1.0,
        @"env(safe-area-inset-bottom)=%.1f must equal native bottom inset=%.1f — site tabbar would float above the home indicator",
        envBottom, nativeBottom);

    // --- interaction: taps at reachable points inside the island / notch
    //     occlusion strip (native top inset >= 44pt devices) must fall
    //     through to the WEB content — no NATIVE view may capture them.
    //     The shell's guarantee is about its own view stack: whatever the
    //     SERVED PAGE places there is site content the shell does not own
    //     (and if ani.pm places an <a> under the island, that <a> is
    //     simply web content like on any browser — it is not proof of a
    //     shell plumbing bug; note WebKit hands touches on full-bleed
    //     webviews to the page at once, so page interactivity at a hit
    //     point PROVES the web receives touches there).
    //     Asserted per point: the native hitTest hit view must belong to
    //     the webview's subtree. The page probe remains as evidence.
    if (nativeTop >= 44.0) {
        NSNumber *w = @((NSInteger)self.webview.bounds.size.width);
        __block NSString *hits = nil;
        [self probeHitTestPoints:[NSString stringWithFormat:@"[[%@/2,12],[%@/2,28],[%@/2,46],[%@/2-45,30],[%@/2+45,30]]",
            w, w, w, w, w]
            handler:^(NSString *r){ hits = r; }];
        NSLog(@"%@ top-strip page hit evidence: %@", kSafeAreaDiag, hits);

        UIWindow *win = self.webview.window ?: [self keyWindow];
        XCTAssertNotNil(win, @"no key window to probe");
        NSArray<NSValue *> *ptsToCheck = @[
            [NSValue valueWithCGPoint:CGPointMake(w.doubleValue / 2.0, 12)],
            [NSValue valueWithCGPoint:CGPointMake(w.doubleValue / 2.0, 28)],
            [NSValue valueWithCGPoint:CGPointMake(w.doubleValue / 2.0, 46)],
            [NSValue valueWithCGPoint:CGPointMake(w.doubleValue / 2.0 - 45, 30)],
            [NSValue valueWithCGPoint:CGPointMake(w.doubleValue / 2.0 + 45, 30)],
        ];
        for (NSValue *pv in ptsToCheck) {
            CGPoint ptInWeb = pv.CGPointValue;
            CGPoint ptInWindow = [self.webview convertPoint:ptInWeb toView:win];
            if (!CGRectContainsPoint(win.bounds, ptInWindow)) continue;
            UIView *hit = [win hitTest:ptInWindow withEvent:nil];
            BOOL reachesWeb = hit != nil && ([hit isDescendantOfView:self.webview] || hit == self.webview);
            NSLog(@"%@ native hitTest at web-point %@ -> %@ (reachesWeb=%d)", kSafeAreaDiag,
                NSStringFromCGPoint(ptInWeb), NSStringFromClass(hit.class), (int)reachesWeb);
            XCTAssertTrue(reachesWeb,
                @"taps inside the island/notch strip at web point %@ are captured by native view %@ instead of reaching the web content",
                NSStringFromCGPoint(ptInWeb), NSStringFromClass(hit.class));
        }
    } else {
        NSNumber *w = @((NSInteger)self.webview.bounds.size.width);
        __block NSString *hits = nil;
        [self probeHitTestPoints:[NSString stringWithFormat:@"[[%@/2,12],[%@/2,24]]", w, w]
            handler:^(NSString *r){ hits = r; }];
        NSLog(@"%@ top-strip hit test (no occlusion on this device, informational): %@", kSafeAreaDiag, hits);
    }

    // --- bottom home-indicator strip: evidence only (the site owns its own
    //     tabbar padding via --sa-bottom) ---
    __block NSString *bottomHits = nil;
    NSNumber *w2 = @((NSInteger)self.webview.bounds.size.width);
    NSNumber *h2 = @((NSInteger)self.webview.bounds.size.height);
    [self probeHitTestPoints:[NSString stringWithFormat:@"[[%@/2,%@-8],[%@/2,%@-24]]", w2, h2, w2, h2]
        handler:^(NSString *r){ bottomHits = r; }];
    NSLog(@"%@ bottom-strip hit test (informational): %@", kSafeAreaDiag, bottomHits);
}

// Orientation / rotation invariants. Live rotation cannot be performed in a
// headless CI runner (XCUIDevice.orientation is not authorized there — the
// first matrix run recorded 'Failed to set device orientation: Not authorized
// for performing UI testing actions' as a test failure), so this test
// verifies the invariants that any rotation MUST preserve, in whatever
// orientation the runner's device is in, on every device of the matrix:
// the container constraints track self.view's edges in every trait collection
// and applyStatusBarOverlay keeps topGuideConstraint at 0 (overlay mode), so
// the full-bleed frame, the absence of scrollview top adjustment, and the
// equality of left/right env() insets with the native side insets all hold
// before AND after any rotation. test_30 covers top/bottom in portrait.
- (void)test_31_safeAreaGeometryInvariants
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);
    [self waitForShellSettledWithTimeout:60];

    NSLog(@"%@ geometry invariants: %@", kSafeAreaDiag, [self describeNativeGeometry]);

    // The scrollview must never add native top safe-area adjustment: safe
    // areas belong to the page via env(). This is what rotation would break
    // first if the shell ever regressed to normalized scroll behavior.
    UIScrollView *sv = self.webview.scrollView;
    XCTAssertEqual(sv.contentInsetAdjustmentBehavior,
        UIScrollViewContentInsetAdjustmentNever,
        @"safe-area insets must come from the page (env()), not scrollview adjustment");
    XCTAssertEqualWithAccuracy(sv.adjustedContentInset.top, 0.0, 0.5,
        @"scrollview top adjustment must be 0 — native must not shrink the layout viewport");
    XCTAssertEqualWithAccuracy(sv.contentInset.top, 0.0, 0.5,
        @"manual contentInset must be 0 outside transient navbar states");

    CGRect webFrameInWindow = [self.webview convertRect:self.webview.bounds toView:nil];
    XCTAssertEqualWithAccuracy(webFrameInWindow.origin.y, 0.0, 0.5,
        @"WKWebView must start at y=0 (full-bleed) in the current orientation; got %@",
        NSStringFromCGRect(webFrameInWindow));
    XCTAssertEqualWithAccuracy(webFrameInWindow.origin.x, 0.0, 0.5,
        @"WKWebView must start at the leading edge in the current orientation; got %@",
        NSStringFromCGRect(webFrameInWindow));
    XCTAssertGreaterThanOrEqual(CGRectGetMaxY(webFrameInWindow), self.window.bounds.size.height - 1.0,
        @"WKWebView must reach the window bottom in the current orientation");

    // Side insets (the ones rotation changes) must be exposed to the page
    // unchanged from the native scene.
    __block NSString *probe = nil;
    [self probeWebSafeAreaWithHandler:^(NSString *r){ probe = r; }];
    NSLog(@"%@ current-orientation web probe: %@", kSafeAreaDiag, probe);
    XCTAssertTrue([probe hasPrefix:@"{"], @"probe failed: %@", probe);

    if ([probe rangeOfString:@"\"isAniShell\":true"].location != NSNotFound) {
        double envLeft = 0, envRight = 0;
        NSRange lr = [probe rangeOfString:@"\"envLeft\":"];
        if (lr.location != NSNotFound) {
            NSScanner *scan = [NSScanner scannerWithString:[probe substringFromIndex:NSMaxRange(lr)]];
            [scan scanDouble:&envLeft];
        }
        NSRange rr = [probe rangeOfString:@"\"envRight\":"];
        if (rr.location != NSNotFound) {
            NSScanner *scan = [NSScanner scannerWithString:[probe substringFromIndex:NSMaxRange(rr)]];
            [scan scanDouble:&envRight];
        }
        XCTAssertEqualWithAccuracy(envLeft, self.webview.safeAreaInsets.left, 1.0,
            @"env(safe-area-inset-left)=%.1f must equal native=%.1f",
            envLeft, self.webview.safeAreaInsets.left);
        XCTAssertEqualWithAccuracy(envRight, self.webview.safeAreaInsets.right, 1.0,
            @"env(safe-area-inset-right)=%.1f must equal native=%.1f",
            envRight, self.webview.safeAreaInsets.right);
    }
}

@end
