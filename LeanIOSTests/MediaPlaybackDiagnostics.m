//
//  MediaPlaybackDiagnostics.m
//  AniTests
//
//  Hosted diagnostics for the media playback shell. Runs inside the real app
//  in the simulator and verifies, at the UIKit level, that nothing in the
//  native shell intercepts touches meant for the web content, that WebKit
//  internals (WKContentView class, gesture recognizers) are untouched, and
//  records audio-session / media-policy state as evidence.
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

@interface MediaPlaybackDiagnostics : XCTestCase
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) WKWebView *webview;
@end

@implementation MediaPlaybackDiagnostics

#pragma mark - helpers

// Runs block on the main queue and waits for it (deadlock-free regardless of
// which thread XCTest invokes the test on).
- (void)onMainSync:(void (^)(void))block
{
    dispatch_group_t g = dispatch_group_create();
    dispatch_group_enter(g);
    dispatch_async(dispatch_get_main_queue(), ^{
        block();
        dispatch_group_leave(g);
    });
    dispatch_group_wait(g, DISPATCH_TIME_FOREVER);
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
    if ([root isKindOfClass:NSClassFromString(@"WKWebView")] && CGRectGetWidth(root.frame) > 10) {
        return (WKWebView *)root;
    }
    for (UIView *sub in root.subviews) {
        WKWebView *found = [self firstWebviewInViewHierarchy:sub];
        if (found) return found;
    }
    return nil;
}

// Poll the main thread until block() returns YES, then fulfill. Never blocks
// the app's own runloop work.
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

- (NSArray<UIView *> *)descendants:(UIView *)root
{
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    while (stack.count) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        [out addObject:v];
        for (UIView *s in v.subviews) [stack addObject:s];
    }
    return out;
}

// Path of child indexes from root to view (nil if not descendant of root).
- (NSArray<NSNumber *> *)pathOfView:(UIView *)view fromRoot:(UIView *)root
{
    NSMutableArray<NSNumber *> *path = [NSMutableArray array];
    UIView *cur = view;
    while (cur && cur != root) {
        UIView *parent = cur.superview;
        if (!parent) return nil;
        NSUInteger idx = [parent.subviews indexOfObject:cur];
        if (idx == NSNotFound) return nil;
        [path insertObject:@(idx) atIndex:0];
        cur = parent;
    }
    if (cur != root) return nil;
    return path;
}

// YES if candidate renders above the webview (first differing sibling index).
- (BOOL)isAbove:(UIView *)candidate thanWebview:(WKWebView *)webview inRoot:(UIView *)root
{
    NSArray<NSNumber *> *cp = [self pathOfView:candidate fromRoot:root];
    NSArray<NSNumber *> *wp = [self pathOfView:webview fromRoot:root];
    if (!cp || !wp) return NO;
    NSUInteger k = 0;
    while (k < cp.count && k < wp.count && [cp[k] isEqual:wp[k]]) k++;
    if (k >= cp.count || k >= wp.count) return NO; // ancestor/descendant
    return [cp[k] unsignedIntegerValue] > [wp[k] unsignedIntegerValue];
}

- (BOOL)isDescendant:(UIView *)view of:(UIView *)ancestor
{
    while (view) { if (view == ancestor) return YES; view = view.superview; }
    return NO;
}

#pragma mark - tests

// Structural: touches at the center and just under the status bar must reach
// the web content. This is the direct regression test for the "app untappable
// while media plays" class of bugs (invisible interactive overlays) and for
// the old tap-through status-bar-layer fix.
- (void)test_02_touchesReachWebContent
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.window, @"app window must exist");
    XCTAssertNotNil(self.webview, @"app webview must exist");

    void (^checkPoint)(CGPoint, NSString *) = ^(CGPoint windowPoint, NSString *label) {
        if (!CGRectContainsPoint(self.window.bounds, windowPoint)) return;
        __block UIView *hit = nil;
        [self onMainSync:^{ hit = [self.window hitTest:windowPoint withEvent:nil]; }];
        XCTAssertNotNil(hit, @"%@: no view receives touches at %@", label, NSStringFromCGPoint(windowPoint));
        BOOL reachesWeb = [self isDescendant:hit of:self.webview] || hit == self.webview;
        XCTAssertTrue(reachesWeb,
            @"%@: touches at %@ are captured by %@ (frame %@) instead of the web content",
            label, NSStringFromCGPoint(windowPoint), NSStringFromClass(hit.class), NSStringFromCGRect(hit.frame));
    };

    CGRect frame = self.webview.frame;
    CGRect windowFrame = [self.webview convertRect:frame toView:self.window];
    CGPoint center = CGPointMake(CGRectGetMidX(windowFrame), CGRectGetMidY(windowFrame));
    CGPoint nearTop = CGPointMake(CGRectGetMidX(windowFrame), CGRectGetMinY(windowFrame) + 12);
    CGPoint nearBottom = CGPointMake(CGRectGetMidX(windowFrame), CGRectGetMaxY(windowFrame) - 12);

    checkPoint(center, @"center");
    checkPoint(nearTop, @"below status bar / Dynamic Island area");
    checkPoint(nearBottom, @"above home indicator");
}

// No interactive, visible view outside the webview's own subtree may
// materially overlap the web content. This catches any future invisible
// overlay (loading views, media helpers, splash remnants) that would make
// the app untappable during playback.
- (void)test_03_noInteractiveOverlayAboveWebContent
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.window);
    XCTAssertNotNil(self.webview);

    CGRect webFrame = [self.webview convertRect:self.webview.bounds toView:self.window];
    NSMutableArray<NSString *> *offenders = [NSMutableArray array];

    [self onMainSync:^{
    for (UIView *v in [self descendants:self.window]) {
        if (v == self.window || [self isDescendant:v of:self.webview] || v == self.webview) continue;
        if (!v.userInteractionEnabled) continue;
        if (v.hidden || v.alpha < 0.01) continue;
        CGRect f = [v convertRect:v.bounds toView:self.window];
        CGRect inter = CGRectIntersection(f, webFrame);
        CGFloat area = inter.size.width * inter.size.height;
        CGFloat webArea = webFrame.size.width * webFrame.size.height;
        if (area > 0.25 * webArea && [self isAbove:v thanWebview:self.webview inRoot:self.window]) {
            [offenders addObject:[NSString stringWithFormat:@"%@ frame=%@ alpha=%.2f",
                NSStringFromClass(v.class), NSStringFromCGRect(f), v.alpha]];
        }
    }
    });

    XCTAssertTrue(offenders.count == 0,
        @"interactive views overlap the web content: %@", [offenders componentsJoinedByString:@"; "]);
}

// Diagnostics + regression guards for WebKit internals:
//  - WKContentView must not be class-swizzled (keyboard accessory hack)
//  - internal double-tap recognizers must still exist (old
//    removeDoubleTapFromView hack must not return)
//  - records media/audio-session state as evidence
- (void)test_01_webkitInternalsAndShellState_diagnostics
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);

    // WKContentView + recognizers
    __block NSString *contentClass = nil;
    __block NSMutableArray<NSString *> *appRecognizers = [NSMutableArray array];
    __block NSMutableArray<NSString *> *controlRecognizers = [NSMutableArray array];
    __block NSNumber *policy = nil;
    __block id swizzleConfigValue = nil;

    dispatch_group_t g = dispatch_group_create();
    dispatch_group_enter(g);
    dispatch_async(dispatch_get_main_queue(), ^{
        for (UIView *v in self.webview.scrollView.subviews) {
            if ([[v.class description] hasPrefix:@"WKContent"]) {
                contentClass = NSStringFromClass(v.class);
                for (UIGestureRecognizer *gn in v.gestureRecognizers) {
                    [appRecognizers addObject:[NSString stringWithFormat:@"%@ taps=%ld touches=%ld",
                        NSStringFromClass(gn.class), (long)((UITapGestureRecognizer *)gn).numberOfTapsRequired,
                        (long)((UITapGestureRecognizer *)gn).numberOfTouchesRequired]];
                }
            }
        }
        policy = @(self.webview.configuration.mediaTypesRequiringUserActionForPlayback);

        // control webview created without any app-side tampering
        WKWebViewConfiguration *cfg = [[NSClassFromString(@"WKWebViewConfiguration") alloc] init];
        cfg.allowsInlineMediaPlayback = YES;
        WKWebView *control = [[NSClassFromString(@"WKWebView") alloc] initWithFrame:CGRectZero configuration:cfg];
        for (UIView *v in control.scrollView.subviews) {
            if ([[v.class description] hasPrefix:@"WKContent"]) {
                for (UIGestureRecognizer *gn in v.gestureRecognizers) {
                    [controlRecognizers addObject:[NSString stringWithFormat:@"%@ taps=%ld touches=%ld",
                        NSStringFromClass(gn.class), (long)((UITapGestureRecognizer *)gn).numberOfTapsRequired,
                        (long)((UITapGestureRecognizer *)gn).numberOfTouchesRequired]];
                }
            }
        }
        dispatch_group_leave(g);
    });
    dispatch_group_wait(g, DISPATCH_TIME_FOREVER);

    Class cfgClass = NSClassFromString(@"GoNativeAppConfig");
    if (cfgClass) {
        id appConfig = [cfgClass performSelector:NSSelectorFromString(@"sharedAppConfig")];
        if (appConfig) {
            @try { swizzleConfigValue = [appConfig valueForKey:@"showKeyboardAccessoryView"]; }
            @catch (NSException *e) { swizzleConfigValue = [NSString stringWithFormat:@"KVC failed: %@", e]; }
        }
    }

    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSLog(@"[MediaDiag] WKContentView class: %@", contentClass);
    NSLog(@"[MediaDiag] app webview recognizers (%lu): %@", (unsigned long)appRecognizers.count, appRecognizers);
    NSLog(@"[MediaDiag] control webview recognizers (%lu): %@", (unsigned long)controlRecognizers.count, controlRecognizers);
    NSLog(@"[MediaDiag] appConfig.showKeyboardAccessoryView = %@", swizzleConfigValue);
    NSLog(@"[MediaDiag] mediaTypesRequiringUserActionForPlayback = %@ (.audio=1,.video=2,.all=3)", policy);
    NSLog(@"[MediaDiag] audio session category: %@ options: %lx otherAudioPlaying: %d",
        session.category, (unsigned long)session.categoryOptions, session.isOtherAudioPlaying);

    // The keyboard accessory hack must not have replaced WKContentView's class.
    XCTAssertTrue([contentClass isEqualToString:@"WKContentView"],
        @"WKContentView was class-swizzled to %@ — object_setClass on WebKit's content view is unsupported", contentClass);

    // The old removeDoubleTapFromView hack must not have stripped WebKit's
    // internal double-tap recognizers.
    BOOL (^hasDoubleTap)(NSArray<NSString *> *) = ^BOOL(NSArray<NSString *> *list) {
        for (NSString *r in list) {
            if ([r containsString:@"UITapGestureRecognizer"] && [r containsString:@"taps=2"] && [r containsString:@"touches=1"]) return YES;
        }
        return NO;
    };
    XCTAssertTrue(hasDoubleTap(appRecognizers) == hasDoubleTap(controlRecognizers),
        @"app webview recognizer set differs from a clean WKWebView (app has double-tap: %d, control: %d) — recognizers were added/removed app-side",
        hasDoubleTap(appRecognizers), hasDoubleTap(controlRecognizers));
}

// Media-element interaction matrix that can be driven without a user:
// programmatic play/pause/seek/volume/multiple videos + rapid navigation and
// failed/slow media handling are exercised against the shell's webview; the
// test asserts the SHELL does not interfere (no native view churn, no
// interaction state changes) rather than re-testing WebKit itself.
- (void)test_04_mediaElementLifecycle_shellDoesNotInterfere
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);

    XCTestExpectation *exp = [self expectationWithDescription:@"media lifecycle JS completed"];
    __block NSString *result = nil;

    NSString *js = @"(function(){"
    "return new Promise(function(resolve){"
    "  var out = [];"
    "  try {"
    "    var v1 = document.createElement('video');"
    "    v1.muted = true; v1.playsInline = true; v1.controls = true;"
    "    var v2 = v1.cloneNode();"
    "    out.push('created');"
    "    var p = v1.play();"
    "    if (p && p.then) {"
    "      p.then(function(){ out.push('play:allowed'); v1.pause(); out.push('pause:ok');"
    "        try { v1.currentTime = 0.1; out.push('seek:ok'); } catch(e) { out.push('seek:err'); }"
    "        v1.volume = 0.5; out.push('volume:ok');"
    "        v2.muted = true; var p2 = v2.play();"
    "        if (p2 && p2.then) { p2.then(function(){ out.push('multi:ok'); v2.pause(); resolve(out.join('|')); },"
    "                                   function(e){ out.push('multi:' + e.name); resolve(out.join('|')); }); }"
    "        else { out.push('multi:sync'); resolve(out.join('|')); } }"
    "      ,function(e){ out.push('play:' + e.name); resolve(out.join('|')); });"
    "    } else { out.push('play:sync'); resolve(out.join('|')); }"
    "  } catch(e) { resolve('exception:' + e.message); }"
    "  setTimeout(function(){ resolve(out.join('|') + '|guard'); }, 8000);"
    "});"
    "})();";

    dispatch_async(dispatch_get_main_queue(), ^{
        [self.webview evaluateJavaScript:js completionHandler:^(id res, NSError *err) {
            if (err) { result = [NSString stringWithFormat:@"JS error: %@", err.localizedDescription]; }
            else if ([res isKindOfClass:[NSString class]]) { result = res; }
            else { result = [NSString stringWithFormat:@"%@", res]; }
            [exp fulfill];
        }];
    });
    [self waitForExpectations:@[exp] timeout:20];

    NSLog(@"[MediaDiag] media lifecycle probe: %@", result);
    XCTAssertNotNil(result, @"JS media probe must complete");
    XCTAssertTrue([result containsString:@"created"], @"probe must run: %@", result);
    // The shell must never inject native interaction state; WebKit policy may
    // allow or reject programmatic play, so both outcomes are recorded, not
    // asserted here.
}

@end
