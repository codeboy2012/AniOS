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
    //     shell, and the page-visible env insets must equal the native ones ---
    __block NSString *probe = nil;
    [self probeWebSafeAreaWithHandler:^(NSString *r){ probe = r; }];
    NSLog(@"%@ web safe-area probe: %@", kSafeAreaDiag, probe);
    XCTAssertTrue([probe hasPrefix:@"{"], @"safe-area probe failed: %@", probe);

    NSRange isShell = [probe rangeOfString:@"\"isAniShell\":true"];
    if (isShell.location == NSNotFound) {
        // Landed on an interstitial (e.g. Cloudflare challenge). Log and skip
        // the site-specific assertions; the native geometry asserts above and
        // the landscape test still ran.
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

    // --- interaction: no interactive element hit-testable inside the island /
    //     notch occlusion strip (only asserted on devices that actually
    //     occlude the top-center region, i.e. native top inset >= 44pt) ---
    if (nativeTop >= 44.0) {
        NSNumber *w = @((NSInteger)self.webview.bounds.size.width);
        __block NSString *hits = nil;
        [self probeHitTestPoints:[NSString stringWithFormat:@"[[%@/2,12],[%@/2,28],[%@/2,46],[%@/2-45,30],[%@/2+45,30]]",
            w, w, w, w, w]
            handler:^(NSString *r){ hits = r; }];
        NSLog(@"%@ top-strip hit test: %@", kSafeAreaDiag, hits);
        XCTAssertNotNil(hits);
        XCTAssertFalse([hits containsString:@"INTERACTIVE"],
            @"interactive element is hit-testable under the Dynamic Island / notch: %@", hits);
    } else {
        __block NSString *hits = nil;
        NSNumber *w = @((NSInteger)self.webview.bounds.size.width);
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

// Landscape / rotation: the webview must remain full-bleed after rotating,
// with the side insets (left/right) exposed to the page unchanged.
- (void)test_31_safeAreaAfterRotation
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);
    [self waitForShellSettledWithTimeout:60];

    if (UIDevice.currentDevice.userInterfaceIdiom != UIUserInterfaceIdiomPhone) {
        NSLog(@"%@ skipping rotation test on non-phone device", kSafeAreaDiag);
        return;
    }

    @try {
        XCUIDevice.sharedDevice.orientation = UIDeviceOrientationLandscapeLeft;
    } @catch (NSException * __unused ex) {
        NSLog(@"%@ rotation not supported in this environment; skipping", kSafeAreaDiag);
        return;
    }

    // Wait until layout actually reflects landscape.
    XCTestExpectation *landed = [self expectationWithDescription:@"rotated to landscape"];
    __weak typeof(self) wself = self;
    [self waitUntil:^BOOL{
        __strong typeof(wself) sself = wself;
        if (!sself || !sself.webview) return YES;
        return sself.webview.bounds.size.width > sself.webview.bounds.size.height;
    } timeout:15 fulfill:landed];
    [self waitForExpectations:@[landed] timeout:20];

    NSLog(@"%@ landscape geometry: %@", kSafeAreaDiag, [self describeNativeGeometry]);

    CGRect webFrameInWindow = [self.webview convertRect:self.webview.bounds toView:nil];
    XCTAssertEqualWithAccuracy(webFrameInWindow.origin.y, 0.0, 0.5,
        @"WKWebView must stay full-bleed at the top in landscape; got %@",
        NSStringFromCGRect(webFrameInWindow));
    XCTAssertEqualWithAccuracy(webFrameInWindow.origin.x, 0.0, 0.5,
        @"WKWebView must span the window in landscape; got %@",
        NSStringFromCGRect(webFrameInWindow));

    // Side insets must be visible to the page when the device occludes the
    // left edge in landscape (Dynamic Island / notch phones).
    __block NSString *probe = nil;
    [self probeWebSafeAreaWithHandler:^(NSString *r){ probe = r; }];
    NSLog(@"%@ landscape web probe: %@", kSafeAreaDiag, probe);

    if ([probe rangeOfString:@"\"isAniShell\":true"].location != NSNotFound) {
        NSRange envLeftRange = [probe rangeOfString:@"\"envLeft\":"];
        double envLeft = 0;
        if (envLeftRange.location != NSNotFound) {
            NSScanner *scan = [NSScanner scannerWithString:[probe substringFromIndex:NSMaxRange(envLeftRange)]];
            [scan scanDouble:&envLeft];
        }
        double nativeLeft = self.webview.safeAreaInsets.left;
        XCTAssertEqualWithAccuracy(envLeft, nativeLeft, 1.0,
            @"landscape env(safe-area-inset-left)=%.1f must equal native=%.1f", envLeft, nativeLeft);
    }

    // Rotate back so later tests see the default orientation.
    XCTestExpectation *back = [self expectationWithDescription:@"rotated back to portrait"];
    [self waitUntil:^BOOL{
        __strong typeof(wself) sself = wself;
        if (!sself || !sself.webview) return YES;
        return sself.webview.bounds.size.height >= sself.webview.bounds.size.width;
    } timeout:15 fulfill:back];
    XCUIDevice.sharedDevice.orientation = UIDeviceOrientationPortrait;
    [self waitForExpectations:@[back] timeout:20];

    CGRect finalFrame = [self.webview convertRect:self.webview.bounds toView:nil];
    XCTAssertEqualWithAccuracy(finalFrame.origin.y, 0.0, 0.5,
        @"WKWebView must be full-bleed again after rotating back to portrait");
}

@end
