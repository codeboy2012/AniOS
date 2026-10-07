//
//  LEANPerformanceDiagnostics.m
//  AniTests
//
//  Native shell performance measurements, run inside the real app in the
//  simulator. Records structural facts (webview instance count = duplicated
//  webviews check, injected user scripts, native view count) and runtime
//  metrics (memory footprint, evaluateJavaScript round-trip latency as a
//  proxy for shell responsiveness). Values are logged as "[PerfDiag]" lines
//  so CI runs can be compared before/after an optimization; the assertions
//  are structural guards, not performance gates.
//
//  Threading: XCTest test methods run on the main thread; everything here is
//  executed inline on main or observed via main-runloop polling — the same
//  deadlock-free pattern as MediaPlaybackDiagnostics.
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import <UIKit/UIKit.h>
#import <mach/mach.h>

static NSString * const kPerfDiag = @"[PerfDiag]";

@interface LEANPerformanceDiagnostics : XCTestCase
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) WKWebView *webview;
@end

@implementation LEANPerformanceDiagnostics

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

- (void)collectWebviews:(UIView *)root into:(NSMutableArray<WKWebView *> *)out
{
    if (root == nil) return;
    if ([root isKindOfClass:[WKWebView class]]) [out addObject:(WKWebView *)root];
    for (UIView *sub in root.subviews) [self collectWebviews:sub into:out];
}

- (NSInteger)countDescendants:(UIView *)root
{
    NSInteger count = 1;
    for (UIView *sub in root.subviews) count += [self countDescendants:sub];
    return count;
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

- (void)runJS:(NSString *)js handler:(void (^)(NSString *result, NSError *error))handler
{
    XCTestExpectation *exp = [self expectationWithDescription:@"JS eval completed"];
    [self.webview evaluateJavaScript:js completionHandler:^(id res, NSError *err) {
        if (err) handler([NSString stringWithFormat:@"err:%@", err.localizedDescription], err);
        else handler([NSString stringWithFormat:@"%@", res], nil);
        [exp fulfill];
    }];
    [self waitForExpectations:@[exp] timeout:15];
}

#pragma mark - test

- (void)test_10_nativeShellPerformanceMeasurements
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.window, @"app window must exist");
    XCTAssertNotNil(self.webview, @"app webview must exist");

    // --- structural facts ---
    NSMutableArray<WKWebView *> *webviews = [NSMutableArray array];
    [self collectWebviews:self.window into:webviews];
    NSInteger viewCount = [self countDescendants:self.window];

    NSMutableArray<NSString *> *scripts = [NSMutableArray array];
    for (WKUserScript *s in self.webview.configuration.userContentController.userScripts) {
        [scripts addObject:[NSString stringWithFormat:@"len=%lu docEnd=%d",
            (unsigned long)s.source.length, (int)(s.injectionTime == WKUserScriptInjectionTimeAtDocumentEnd)]];
    }

    NSLog(@"%@ WKWebView instances in window hierarchy: %lu (duplicated-webviews check)", kPerfDiag, (unsigned long)webviews.count);
    NSLog(@"%@ injected user scripts: %lu %@", kPerfDiag, (unsigned long)scripts.count, scripts);
    NSLog(@"%@ visible native views in window hierarchy: %ld", kPerfDiag, (long)viewCount);

    // Geolocation shim presence: the shim is a per-page evaluateJavaScript
    // (~2.7KB) whose median:// navigations only exist when the app supports
    // native geolocation. With usesGeolocation=false it must be absent.
    XCTestExpectation *geoExp = [self expectationWithDescription:@"geo shim probe"];
    __block NSString *geoProbe = nil;
    [self.webview evaluateJavaScript:@"typeof median_geolocation_variables" completionHandler:^(id res, NSError *err) {
        geoProbe = err ? [NSString stringWithFormat:@"err:%@", err.localizedDescription] : [NSString stringWithFormat:@"%@", res];
        [geoExp fulfill];
    }];
    [self waitForExpectations:@[geoExp] timeout:15];
    NSLog(@"%@ geolocation shim installed: %@ (undefined = not installed)", kPerfDiag, geoProbe);
    NSLog(@"%@ process uptime: %.1fs phys_footprint: %lld bytes (%.1f MB)",
        kPerfDiag, NSProcessInfo.processInfo.systemUptime, [self physFootprint], [self physFootprint] / (1024.0 * 1024.0));

    // Structural guard: the shell must run exactly one WKWebView for this
    // config (maxWindows=1, no pools) — extra instances would be duplicated
    // webviews burning memory.
    XCTAssertEqual(webviews.count, (NSUInteger)1,
        @"expected exactly 1 WKWebView in the hierarchy, found %lu — duplicated webviews burn memory", (unsigned long)webviews.count);

    // --- shell responsiveness proxy: main-thread JS round-trip latency ---
    NSMutableArray<NSNumber *> *samples = [NSMutableArray array];
    double minMs = 1e9, maxMs = 0, sumMs = 0;
    for (int i = 0; i < 20; i++) {
        CFAbsoluteTime t0 = CFAbsoluteTimeGetCurrent();
        [self runJS:@"1" handler:^(NSString *r, NSError *e){}];
        double ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0;
        [samples addObject:@(ms)];
        sumMs += ms;
        if (ms < minMs) minMs = ms;
        if (ms > maxMs) maxMs = ms;
    }
    double meanMs = sumMs / samples.count;
    NSLog(@"%@ evaluateJavaScript round-trip over %lu calls: mean=%.1fms min=%.1fms max=%.1fms",
        kPerfDiag, (unsigned long)samples.count, meanMs, minMs, maxMs);

    // Loose responsiveness guard (CI simulators are noisy; this catches
    // pathological main-thread blocking, not micro-tuning).
    XCTAssertLessThan(meanMs, 250.0,
        @"main-thread JS round-trip mean %.1fms — shell appears blocked/unresponsive", meanMs);
}

@end
