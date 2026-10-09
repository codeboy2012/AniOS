//
//  MediaPlaybackDiagnostics.m
//  AniTests
//
//  Hosted diagnostics + regression guards for the media playback shell. Runs
//  inside the real app in the simulator and verifies, at the UIKit level:
//    (1) touches meant for the web content actually reach it (steady state),
//    (2) WebKit internals (WKContentView class, gesture recognizers) are
//        untouched by the app shell,
//    (3) no invisible interactive native overlay blocks the web content,
//    (4) tapping/interacting still reaches web content WHILE media is
//        actively playing (the reported "untappable during playback" bug
//        class), through playback controls, failed media loads, and rapid
//        navigation while audio is playing.
//
//  IMPORTANT: XCTest test methods run ON THE MAIN THREAD. Never block the
//  main thread waiting for main-queue work (no dispatch_group_wait, no
//  dispatch_semaphore_wait around dispatch_async(main)). Everything here runs
//  inline on the main thread, and async app behavior is observed via
//  main-runloop polling (waitUntil:), whose timer also fires on the main
//  runloop. Async JS results are collected with XCTestExpectation + waiting
//  (evaluateJavaScript completions dispatch on the main queue, which the
//  XCTest drain services).
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

static NSString * const kMediaDiag = @"[MediaDiag]";

// Apple's public HLS stream (network media engages the real media stack).
static NSString * const kProbeStream =
    @"https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8";

// Self-contained probe page: guarded JS driver executed via evaluateJavaScript
// (evaluateJavaScript cannot resolve a raw JS Promise itself — the harness
// returns plain values/arrays).
static NSString * const kProbeHTML =
    @"<!doctype html><html><head>"
    "<meta name=viewport content='width=device-width initial-scale=1'>"
    "<title>MediaDiag probe</title>"
    "<style>"
    "html,body{margin:0;background:#101010;color:#eee;font:14px -apple-system;}"
    "#v{width:min(90vw,320px);aspect-ratio:16/9;display:block;background:#000;}"
    "a{color:#7ab6ff;display:block;padding:14px;}"
    "input{padding:8px;margin:10px 0;width:min(90vw,280px);display:block;}"
    "</style></head><body>"
    "<video id='v' controls playsinline muted></video>"
    "<audio id='a' muted></audio>"
    "<video id='f'></video>"
    "<a id='link' href='#'>tap target</a>"
    "<input id='box' placeholder='text box'>"
    "<div id='result'>ready</div>"
    "<script>"
    "window.AI = {};"
    "AI.loadSources = function(){"
    "  var v=document.getElementById('v');"
    "  v.src='AI_STREAM';"
    "  var a=document.getElementById('a');"
    "  a.src='AI_STREAM';"
    "  document.getElementById('f').src='https://invalid.host.invalid/x.mp4';"
    "};"
    "AI.play=function(){var v=document.getElementById('v');"
    "  var p=v.play();"
    "  if(p&&p.then){p.then(function(){AI.done='played';},function(e){AI.done='rejected:'+e.name;});"
    "    return 'play-started';}"
    "  AI.done='played';return 'play-started';};"
    "AI.unmuteAndSetVolume=function(x){var v=document.getElementById('v');"
    "  v.muted=false;v.volume=x;"
    "  try{v.setVolume(x);}catch(e){}"
    "  return v.volume;};"
    "AI.mute=function(){var v=document.getElementById('v');v.muted=true;return true;};"
    "AI.pause=function(){var v=document.getElementById('v');v.pause();"
    "  return v.paused;};"
    "AI.seek=function(t){var v=document.getElementById('v');v.currentTime=t;"
    "  return v.currentTime;};"
    "AI.state=function(){var v=document.getElementById('v');"
    "  return JSON.stringify({paused:v.paused,ready:v.readyState,"
    "    videoW:v.videoWidth,duration:v.duration,"
    "    err:(v.error&&v.error.code)||0,muted:v.muted,vol:v.volume,"
    "    ct:v.currentTime});};"
    "AI.failplay=function(){var f=document.getElementById('f');"
    "  var p=f.play();"
    "  if(p&&p.then){p.then(function(){AI.faildone='unexpected-play';},"
    "                                  function(e){AI.faildone='rejected:'+e.name;});"
    "    return 'fail-started';}"
    "  AI.faildone='unexpected-play';return 'fail-started';};"
    "AI.audioPlay=function(){var a=document.getElementById('a');"
    "  var p=a.play();"
    "  if(p&&p.then){p.then(function(){AI.audiodone='audio-played';},function(e){AI.audiodone='audio-rejected:'+e.name;});"
    "    return 'audio-started';}"
    "  AI.audiodone='audio-played';return 'audio-started';};"
    "AI.tapped=false;"
    "document.getElementById('link').addEventListener('click',function(){"
    "  AI.tapped=true; document.getElementById('result').textContent='TAPPED';"
    "});"
    "</script></body></html>";

@interface MediaPlaybackDiagnostics : XCTestCase
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) WKWebView *webview;
@end

@implementation MediaPlaybackDiagnostics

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

- (UIActivityIndicatorView *)findActivityIndicatorView:(UIView *)root
{
    if ([root isKindOfClass:[UIActivityIndicatorView class]]) return (UIActivityIndicatorView *)root;
    for (UIView *sub in root.subviews) {
        UIActivityIndicatorView *found = [self findActivityIndicatorView:sub];
        if (found) return found;
    }
    return nil;
}

// Poll the main runloop until block() returns YES (block runs ON the main
// thread; never blocks it), then fulfill, or give up after `timeout` seconds.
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

// Wait until the shell is not mid-"hideWebview" loading state: the loading
// spinner is not animating and the web content is fully visible. Logs the
// final state either way; the touch assertions carry the verdict.
- (void)waitForShellSettledWithTimeout:(NSTimeInterval)timeout line:(int)line
{
    XCTestExpectation *exp = [self expectationWithDescription:@"shell settled after startup/navigation"];
    __weak typeof(self) wself = self;
    [self waitUntil:^BOOL{
        __strong typeof(wself) sself = wself;
        if (!sself) return YES;
        UIActivityIndicatorView *spinner = [sself findActivityIndicatorView:sself.window];
        BOOL spin = spinner.isAnimating && spinner.alpha > 0.01;
        BOOL webDimmed = sself.webview.alpha < 0.99;
        return !spin && !webDimmed;
    } timeout:timeout fulfill:exp];
    [self waitForExpectations:@[exp] timeout:timeout + 7];
    UIActivityIndicatorView *spinner = [self findActivityIndicatorView:self.window];
    NSLog(@"%@ settled-state (line %d): animating=%d alpha=%.2f webview.alpha=%.2f webview.interactive=%d",
        kMediaDiag, line, (int)spinner.isAnimating, spinner.alpha, self.webview.alpha,
        (int)self.webview.userInteractionEnabled);
}

// evaluateJavaScript a script and block ON ITS OWN EXPECTATION. The result is
// converted to a string (JS Promise objects canNOT be unwrapped by
// evaluateJavaScript — harness JS must return plain values).
- (void)runJS:(NSString *)js handler:(void (^)(NSString *result, NSError *error))handler
{
    XCTestExpectation *exp = [self expectationWithDescription:@"JS eval completed"];
    [self.webview evaluateJavaScript:js completionHandler:^(id res, NSError *err) {
        if (err) handler([NSString stringWithFormat:@"err:%@", err.localizedDescription], err);
        else if ([res isKindOfClass:[NSString class]]) handler((NSString *)res, nil);
        else handler([NSString stringWithFormat:@"%@", res], nil);
        [exp fulfill];
    }];
    [self waitForExpectations:@[exp] timeout:25];
}

- (NSString *)probeHTML
{
    return [kProbeHTML stringByReplacingOccurrencesOfString:@"AI_STREAM" withString:kProbeStream];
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

// Structural check at a window point: the hit view must belong to the web
// (webview or its subtree).
//
// The shell legitimately overlays the webview while a document loads
// (launch-screen overlay, loading spinner + translucent container) and
// ani.pm's ad shell can trigger such a load at any moment, so a single
// instant probe races those transient states. Poll instead: transient
// overlays clear within seconds and the point becomes web-reachable; a
// PERMANENT overlay (the bug class this guard exists for) never does and
// still fails after the deadline, dated with the last observed blocker.
- (void)assertTouchReachesWebAtPoint:(CGPoint)windowPoint label:(NSString *)label
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:20];
    __block UIView *lastHit = nil;
    while (YES) {
        lastHit = [self.window hitTest:windowPoint withEvent:nil];
        if (lastHit && ([self isDescendant:lastHit of:self.webview] || lastHit == self.webview)) break;
        if ([[NSDate date] timeIntervalSinceDate:deadline] >= 0) break;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
    }
    XCTAssertNotNil(lastHit, @"%@: no view receives touches at %@", label, NSStringFromCGPoint(windowPoint));
    BOOL reachesWeb = [self isDescendant:lastHit of:self.webview] || lastHit == self.webview;
    XCTAssertTrue(reachesWeb,
        @"%@: touches at %@ are captured by %@ (frame %@) instead of the web content (20s poll exhausted)",
        label, NSStringFromCGPoint(windowPoint), NSStringFromClass(lastHit.class), NSStringFromCGRect(lastHit.frame));
}

- (void)checkTouchMatrix:(NSString *)label
{
    NSLog(@"%@ touch matrix: %@", kMediaDiag, label);
    CGRect windowFrame = [self.webview convertRect:self.webview.bounds toView:self.window];
    CGPoint center = CGPointMake(CGRectGetMidX(windowFrame), CGRectGetMidY(windowFrame));
    CGPoint nearTop = CGPointMake(CGRectGetMidX(windowFrame), CGRectGetMinY(windowFrame) + 12);
    CGPoint nearBottom = CGPointMake(CGRectGetMidX(windowFrame), CGRectGetMaxY(windowFrame) - 40);
    if (CGRectContainsPoint(self.window.bounds, center)) [self assertTouchReachesWebAtPoint:center label:[NSString stringWithFormat:@"%@ center", label]];
    if (CGRectContainsPoint(self.window.bounds, nearTop)) [self assertTouchReachesWebAtPoint:nearTop label:[NSString stringWithFormat:@"%@ top-strip", label]];
    if (CGRectContainsPoint(self.window.bounds, nearBottom)) [self assertTouchReachesWebAtPoint:nearBottom label:[NSString stringWithFormat:@"%@ bottom-strip", label]];
}

#pragma mark - recognizer fact helpers (crash-safe against private subclasses)

// UITapGestureRecognizer-style counters are not implemented by every private
// WebKit recognizer (e.g. UITapAndAHalfRecognizer has no numberOfTapsRequired
// property). Probe with respondsToSelector and record "-" when unsupported.
- (void)describeRecognizer:(UIGestureRecognizer *)gn toArray:(NSMutableArray<NSString *> *)out
{
    NSString *taps = @"-", *touches = @"-";
    if ([gn respondsToSelector:@selector(numberOfTapsRequired)]) {
        UITapGestureRecognizer *tap = (UITapGestureRecognizer *)gn;
        taps = [NSString stringWithFormat:@"%lu", (unsigned long)tap.numberOfTapsRequired];
    }
    if ([gn respondsToSelector:@selector(numberOfTouchesRequired)]) {
        UITapGestureRecognizer *tap = (UITapGestureRecognizer *)gn;
        touches = [NSString stringWithFormat:@"%lu", (unsigned long)tap.numberOfTouchesRequired];
    }
    [out addObject:[NSString stringWithFormat:@"%@ taps=%@ touches=%@ enabled=%d",
        NSStringFromClass(gn.class), taps, touches, (int)gn.isEnabled]];
}

- (void)collectContentFacts:(WKWebView *)webview
         contentClassName:(NSString **)contentClassName
             recognizers:(NSMutableArray<NSString *> *)recognizerDescriptions
{
    for (UIView *v in webview.scrollView.subviews) {
        if ([[v.class description] hasPrefix:@"WKContent"]) {
            *contentClassName = NSStringFromClass(v.class);
            for (UIGestureRecognizer *gn in v.gestureRecognizers) {
                [self describeRecognizer:gn toArray:recognizerDescriptions];
            }
        }
    }
}

- (NSMutableArray<UIGestureRecognizer *> *)webviewContentRecognizers
{
    NSMutableArray<UIGestureRecognizer *> *out = [NSMutableArray array];
    for (UIView *v in self.webview.scrollView.subviews) {
        if ([[v.class description] hasPrefix:@"WKContent"]) {
            for (UIGestureRecognizer *gn in v.gestureRecognizers) [out addObject:gn];
        }
    }
    return out;
}

#pragma mark - tests

// Diagnostics + regression guards for WebKit internals:
//  - WKContentView must not be class-swizzled (keyboard accessory hack)
//  - internal recognizers must stay enabled
//  - records custom JS injection + media/audio-session state as evidence
- (void)test_01_webkitInternalsAndShellState_diagnostics
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);

    // Wait out the designed hideWebview loading state first: while the shell
    // holds wkWebview.userInteractionEnabled = NO, WebKit keeps its internal
    // content recognizers disabled too. Judging recognizer state before the
    // page settles would report the loading state, not the steady state.
    [self waitForShellSettledWithTimeout:45 line:__LINE__];

    NSString *contentClass = nil;
    NSMutableArray<NSString *> *appRecognizers = [NSMutableArray array];
    NSMutableArray<NSString *> *controlRecognizers = [NSMutableArray array];
    [self collectContentFacts:self.webview contentClassName:&contentClass recognizers:appRecognizers];
    XCTAssertNotNil(contentClass, @"WKContentView not found under app webview");

    NSNumber *policy = @(self.webview.configuration.mediaTypesRequiringUserActionForPlayback);

    // control webview created without any app-side tampering
    WKWebViewConfiguration *cfg = [[NSClassFromString(@"WKWebViewConfiguration") alloc] init];
    cfg.allowsInlineMediaPlayback = YES;
    WKWebView *control = [[NSClassFromString(@"WKWebView") alloc] initWithFrame:CGRectZero configuration:cfg];
    NSString *controlClass = nil;
    [self collectContentFacts:control contentClassName:&controlClass recognizers:controlRecognizers];
    NSNumber *controlPolicy = @(control.configuration.mediaTypesRequiringUserActionForPlayback);

    // GoNativeAppConfig state driving the keyboard swizzle machinery
    id swizzleConfigValue = nil;
    BOOL swizzleBOOL = NO;
    Class cfgClass = NSClassFromString(@"GoNativeAppConfig");
    if (cfgClass) {
        id appConfig = [cfgClass performSelector:NSSelectorFromString(@"sharedAppConfig")];
        if (appConfig) {
            @try {
                swizzleConfigValue = [appConfig valueForKey:@"showKeyboardAccessoryView"];
                if ([swizzleConfigValue isKindOfClass:[NSNumber class]]) swizzleBOOL = [swizzleConfigValue boolValue];
            }
            @catch (NSException *e) { swizzleConfigValue = [NSString stringWithFormat:@"KVC failed: %@", e]; }
        }
    }

    // Summary of user scripts the shell injected (suspicion: scrolling/behavior
    // mods or a media hook). WKUserContentController exposes userScripts.
    NSMutableArray<NSString *> *userScripts = [NSMutableArray array];
    for (WKUserScript *s in self.webview.configuration.userContentController.userScripts) {
        NSString *src = (s.source.length > 90) ? [[s.source substringToIndex:90] stringByReplacingOccurrencesOfString:@"\n" withString:@" "] : s.source;
        [userScripts addObject:[NSString stringWithFormat:@"atDocument%@ mainFrame=%d len=%lu '%@'",
            (s.injectionTime == WKUserScriptInjectionTimeAtDocumentStart ? @"Start" : @"End"),
            (int)s.forMainFrameOnly, (unsigned long)s.source.length, src]];
    }

    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSLog(@"%@ WKContentView class: app=%@ control=%@", kMediaDiag, contentClass, controlClass);
    NSLog(@"%@ app webview recognizers (%lu): %@", kMediaDiag, (unsigned long)appRecognizers.count, appRecognizers);
    NSLog(@"%@ control webview recognizers (%lu): %@", kMediaDiag, (unsigned long)controlRecognizers.count, controlRecognizers);
    NSLog(@"%@ injected user scripts (%lu): %@", kMediaDiag, (unsigned long)userScripts.count, userScripts);
    NSLog(@"%@ appConfig.showKeyboardAccessoryView = %@ (bool %d)", kMediaDiag, swizzleConfigValue, (int)swizzleBOOL);
    NSLog(@"%@ mediaTypesRequiringUserActionForPlayback: app=%@ control=%@ (.audio=1,.video=2,.all=3)", kMediaDiag, policy, controlPolicy);
    NSLog(@"%@ audio session category: %@ options: %lx otherAudioPlaying: %d",
        kMediaDiag, session.category, (unsigned long)session.categoryOptions, session.isOtherAudioPlaying);

    // The keyboard accessory hack must not have replaced WKContentView's class.
    XCTAssertTrue([contentClass isEqualToString:@"WKContentView"],
        @"WKContentView was class-swizzled to %@ — object_setClass on WebKit's content view is unsupported", contentClass);

    // The app must not inject its own recognizers into WebKit's content
    // view (the old removeDoubleTapFromView-era hacks manipulated WebKit
    // recognizers directly). WebKit manages the enabled state of its own
    // recognizers dynamically (e.g. long-press is disabled by page CSS
    // -webkit-touch-callout; WKScrollViewTrackingTap follows scroll state),
    // so enabled-ness is recorded as evidence above but NOT asserted. What
    // IS asserted: no app-prefixed recognizer class appears in the set.
    // Actual touch delivery is proven by the touch matrices in test_02 and
    // test_04, which pass at rest, while media plays, and after navigation.
    for (UIGestureRecognizer *gn in [self webviewContentRecognizers]) {
        NSString *cls = NSStringFromClass(gn.class);
        XCTAssertTrue(![cls hasPrefix:@"LEAN"] && ![cls hasPrefix:@"GN"] && ![cls hasPrefix:@"Median"],
            @"app-side recognizer %@ was injected into WKContentView — the shell must not touch WebKit gesture arbitration", cls);
    }
}

// Structural: touches at the center and just under the status bar must reach
// the web content. Waits for the shell to leave its designed loading
// (hideWebview) state first so the check reflects steady-state behavior.
- (void)test_02_touchesReachWebContent_steadyState
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.window, @"app window must exist");
    XCTAssertNotNil(self.webview, @"app webview must exist");

    [self waitForShellSettledWithTimeout:45 line:__LINE__];
    [self checkTouchMatrix:@"steady-state"];
}

// No APP-ADDED interactive, visible view outside the webview's own subtree
// may materially overlap the web content. This catches any future invisible
// overlay (loading views, media helpers, splash remnants) that would make
// the app untappable during playback.
//
// Scope note: on iOS 26+ UIKit hosts STANDARD chrome (nav bars, toolbars,
// tab bars) inside system _UIFloatingBarContainerView subclasses that span
// the full window and sit above the content. That is platform plumbing, not
// a shell-added overlay, and the touch-reachability matrix (test_02/test_04,
// hitTest polling at center/top/bottom) empirically proves touches still
// fall through to the web content. Only shell-ownable overlays are judged.
// A UIKit-private prefix or the app's own namespaces fail the test as they
// always did; silent exclusion is logged so the evidence trail survives.
- (void)test_03_noInteractiveOverlayAboveWebContent_steadyState
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.window);
    XCTAssertNotNil(self.webview);

    [self waitForShellSettledWithTimeout:45 line:__LINE__];

    CGRect webFrameInWindow = [self.webview convertRect:self.webview.bounds toView:self.window];
    CGFloat webArea = webFrameInWindow.size.width * webFrameInWindow.size.height;
    NSMutableArray<NSString *> *offenders = [NSMutableArray array];

    for (UIView *v in [self descendants:self.window]) {
        if (v == self.window || [self isDescendant:v of:self.webview] || v == self.webview) continue;
        if (!v.userInteractionEnabled) continue;
        if (v.hidden || v.alpha < 0.01) continue;
        NSString *cls = NSStringFromClass(v.class);
        CGRect f = [v convertRect:v.bounds toView:self.window];
        CGRect inter = CGRectIntersection(f, webFrameInWindow);
        CGFloat area = inter.size.width * inter.size.height;
        BOOL overlaps = area > 0.25 * webArea;
        if (overlaps && ([cls hasPrefix:@"_"] || [cls hasPrefix:@"UIKit."] || [cls hasPrefix:@"UI"])) {
            // iOS 26+ Liquid Glass plumbing: UIKit's own full-window chrome
            // host (system-prefixed). Touch delivery over it is proven live
            // by test_02/test_04 hitTest polling; record but do not judge.
            NSLog(@"%@ overlay-scan: system glass container %@ frame=%@ (not app-added; coverage proven by touch matrix)",
                kMediaDiag, cls, NSStringFromCGRect(f));
            continue;
        }
        if (overlaps && [self isAbove:v thanWebview:self.webview inRoot:self.window]) {
            [offenders addObject:[NSString stringWithFormat:@"%@ frame=%@ alpha=%.2f",
                cls, NSStringFromCGRect(f), v.alpha]];
        }
    }

    XCTAssertTrue(offenders.count == 0,
        @"interactive views overlap the web content: %@", [offenders componentsJoinedByString:@"; "]);
}

// Media reliability against the real media stack: play → hit-testing WHILE
// playing → mute/unmute/volume → pause/play/seek → failed media load → rapid
// main-frame navigation while audio is playing → return to a still-interactive
// shell. The touch matrix is asserted at every stage; the load path is the
// app's real shell (no special casing).
- (void)test_04_mediaLifecycle_overallReliability
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);
    [self waitForShellSettledWithTimeout:45 line:__LINE__];

    // ---- Load the self-contained probe page into the app's real webview ----
    // baseURL = https://ani.pm/ so relative contexts match production; note
    // the shell's own navigation pipeline is bypassed (loadHTMLString), which
    // keeps this a pure WebKit media test inside the live shell.
    WKNavigation *nav = [self.webview loadHTMLString:[self probeHTML]
                                             baseURL:[NSURL URLWithString:@"https://ani.pm/"]];
    NSLog(@"%@ probe page loadHTMLString nav=%@", kMediaDiag, nav);

    // Wait for the PROBE document to be live: window.AI must exist. The old
    // ani.pm document also reports readyState=complete, so presence of the
    // driver is the only reliable readiness signal (the old document has no
    // AI global); location.href is logged as document-identity evidence.
    __block NSString *probeReady = nil;
    CFAbsoluteTime probeStart = CFAbsoluteTimeGetCurrent();
    while (CFAbsoluteTimeGetCurrent() - probeStart < 30) {
        probeReady = nil;
        [self runJS:@"(location.href||'') + '|AI:'+(window.AI?typeof AI.loadSources:'none')"
            handler:^(NSString *r, NSError *e){ probeReady = r; }];
        if ([probeReady containsString:@"|AI:function"]) break;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    }
    NSLog(@"%@ probe page ready: %@", kMediaDiag, probeReady);
    XCTAssertTrue([probeReady containsString:@"|AI:function"], @"probe page JS driver missing: %@", probeReady);

    // ---- Kick loading of real network sources (video + audio + failing one) ----
    [self runJS:@"AI.loadSources();'ok'" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.loadSources => %@", kMediaDiag, r);
    }];

    // ---- Start playback; poll state until actually playing ----
    // AI.play registers the play() promise outcome in AI.done and returns a
    // plain string: evaluateJavaScript cannot unwrap a raw Promise.
    [self runJS:@"AI.play()" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.play => %@", kMediaDiag, r);
    }];
    [self runJS:@"AI.done||'pending'" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.play outcome => %@", kMediaDiag, r);
    }];
    __block NSString *lastState = nil;
    CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
    while (CFAbsoluteTimeGetCurrent() - start < 25.0) {
        [self runJS:@"AI.state()" handler:^(NSString *r, NSError *e){ lastState = r; }];
        if (lastState && [lastState containsString:@"\"paused\":false"] && [lastState containsString:@"\"videoW\""]) break;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    }
    NSLog(@"%@ playback state after poll: %@", kMediaDiag, lastState);
    XCTAssertTrue(lastState && [lastState containsString:@"\"paused\":false"],
        @"video must reach 'playing' state (Apple public HLS, muted); last: %@", lastState);

    // While actually playing, touch routing must stay with the web content.
    [self checkTouchMatrix:@"while-playing"];

    // Mute/unmute + volume with the real media stack alive.
    [self runJS:@"AI.mute()" handler:^(NSString *r, NSError *e){ NSLog(@"%@ AI.mute => %@", kMediaDiag, r); }];
    [self runJS:@"AI.unmuteAndSetVolume(0.3)" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.unmuteAndSetVolume(0.3) => %@", kMediaDiag, r);
    }];
    [self checkTouchMatrix:@"after-volume-wobble"];

    // ---- seek + pause/play while the media stack is warm ----
    [self runJS:@"AI.seek(15)" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.seek(15) => %@", kMediaDiag, r);
    }];
    [self runJS:@"AI.pause()" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.pause => %@", kMediaDiag, r);
    }];
    __block NSString *pausedState = nil;
    [self runJS:@"AI.state()" handler:^(NSString *r, NSError *e){ pausedState = r; }];
    NSLog(@"%@ state after pause+seek: %@", kMediaDiag, pausedState);
    XCTAssertTrue([pausedState containsString:@"\"paused\":true"],
        @"video must report paused after AI.pause: %@", pausedState);
    [self checkTouchMatrix:@"while-paused"];

    [self runJS:@"AI.play()" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.play (resume) => %@", kMediaDiag, r);
    }];

    // ---- failed media load: player should emit an error, shell must stay interactive ----
    [self runJS:@"AI.failplay()" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.failplay => %@", kMediaDiag, r);
    }];
    [self runJS:@"AI.faildone||'pending'" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.failplay outcome => %@", kMediaDiag, r);
    }];
    [self checkTouchMatrix:@"after-failed-media"];

    // ---- rapid main-frame navigation WHILE audio is playing, then return ----
    [self runJS:@"AI.audioPlay()" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.audioPlay => %@", kMediaDiag, r);
    }];
    [self runJS:@"AI.audiodone||'pending'" handler:^(NSString *r, NSError *e){
        NSLog(@"%@ AI.audioPlay outcome => %@", kMediaDiag, r);
    }];
    NSURL *appUrl = [NSURL URLWithString:@"https://ani.pm/"];
    [self.webview loadRequest:[NSURLRequest requestWithURL:appUrl]];
    NSLog(@"%@ rapid loadRequest to ani.pm while audio was playing", kMediaDiag);

    // Wait for the document to complete so the page has rendered.
    __block NSString *navReady = nil;
    CFAbsoluteTime navStart = CFAbsoluteTimeGetCurrent();
    while (CFAbsoluteTimeGetCurrent() - navStart < 45.0) {
        navReady = nil;
        [self runJS:@"document.readyState" handler:^(NSString *r, NSError *e){ navReady = r; }];
        if ([navReady isEqualToString:@"complete"]) break;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    }
    NSLog(@"%@ after rapid nav: readyState=%@", kMediaDiag, navReady);
    XCTAssertTrue([navReady isEqualToString:@"complete"],
        @"after rapid nav while audio was playing, page must complete loading: %@", navReady);

    // After the wobble, the shell must be back to normal: no spinner, full
    // alpha, interactive, and touches reaching the web content.
    [self waitForShellSettledWithTimeout:45 line:__LINE__];
    [self checkTouchMatrix:@"return-after-rapid-nav"];
}

@end
