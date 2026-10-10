//
//  WKWebViewCompatibilityDiagnostics.m
//  AniTests
//
//  WKWebView compatibility audit, run inside the real app against the live
//  https://ani.pm page. Verifies web-platform features the shell must leave
//  working (storage, dialogs, element fullscreen), records the runtime DOM
//  surface, and asserts that nothing the shell injects takes over page
//  navigation (no window.open replacement, no click cancelation, no element
//  removal).
//
//  Threading: XCTest test methods run on the main thread; everything here is
//  executed inline on main or observed via main-runloop polling — the same
//  deadlock-free pattern as the other diagnostics.
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import <UIKit/UIKit.h>

static NSString * const kCompatDiag = @"[CompatDiag]";

@interface WKWebViewCompatibilityDiagnostics : XCTestCase
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) WKWebView *webview;
@end

@implementation WKWebViewCompatibilityDiagnostics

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

// Wait until the shell's designed loading state (hideWebview) is over.
- (void)waitForShellSettledWithTimeout:(NSTimeInterval)timeout line:(int)line
{
    XCTestExpectation *exp = [self expectationWithDescription:@"shell settled"];
    [self waitUntil:^BOOL{
        __strong typeof(self) sself = self;
        if (!sself || !sself.window) return YES;
        BOOL webDimmed = sself.webview.alpha < 0.99;
        return !webDimmed;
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

#pragma mark - test

- (void)test_20_webPlatformCompatibility_liveSite
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);
    [self waitForShellSettledWithTimeout:60 line:__LINE__];

    // --- document identity: the shell must be on the real site over https ---
    __block NSString *href = nil;
    [self runJS:@"location.href" handler:^(NSString *r, NSError *e){ href = r; }];
    NSLog(@"%@ document URL: %@", kCompatDiag, href);
    XCTAssertTrue([href hasPrefix:@"https://ani.pm"], @"shell must be on https://ani.pm, got %@", href);

    // --- HTML5 Element Fullscreen API must be available (shell enables
    //     WKPreferences.isElementFullscreenEnabled; video players request
    //     fullscreen on container elements) ---
    __block NSString *fullscreen = nil;
    [self runJS:@"JSON.stringify({"
        "fullscreenEnabled: !!document.fullscreenEnabled || !!document.webkitFullscreenEnabled,"
        "requestFullscreen: typeof document.documentElement.requestFullscreen !== 'undefined' ||"
        "                   typeof document.documentElement.webkitRequestFullscreen !== 'undefined'"
        "})" handler:^(NSString *r, NSError *e){ fullscreen = r; }];
    NSLog(@"%@ element fullscreen API: %@", kCompatDiag, fullscreen);
    XCTAssertTrue([fullscreen containsString:@"\"fullscreenEnabled\":true"],
        @"document.fullscreenEnabled is false — WKPreferences.isElementFullscreenEnabled is not taking effect: %@", fullscreen);
    XCTAssertTrue([fullscreen containsString:@"\"requestFullscreen\":true"],
        @"Element.requestFullscreen unavailable: %@", fullscreen);

    // --- storage: localStorage / sessionStorage / IndexedDB must be present
    //     and functional on the persistent data store ---
    __block NSString *storage = nil;
    [self runJS:@"(function(){"
        "try { localStorage.setItem('__compat','1'); var ls = localStorage.getItem('__compat'); localStorage.removeItem('__compat');"
        "  return JSON.stringify({localStorage: ls === '1', sessionStorage: !!window.sessionStorage, indexedDB: !!window.indexedDB,"
        "    cookieAccess: document.cookie !== undefined"
        "  });"
        "} catch(e) { return JSON.stringify({error: String(e)}); }"
        "})()" handler:^(NSString *r, NSError *e){ storage = r; }];
    NSLog(@"%@ storage APIs: %@", kCompatDiag, storage);
    XCTAssertTrue([storage containsString:@"\"localStorage\":true"], @"localStorage broken: %@", storage);
    XCTAssertTrue([storage containsString:@"\"sessionStorage\":true"], @"sessionStorage unavailable: %@", storage);
    XCTAssertTrue([storage containsString:@"\"indexedDB\":true"], @"IndexedDB unavailable: %@", storage);
    XCTAssertFalse([storage containsString:@"\"error\""], @"storage probe errored: %@", storage);

    // --- native JS dialogs: alert()/confirm()/prompt() only work when the
    //     WKUIDelegate implements the panel callbacks. A live confirm() probe
    //     can't be validated headlessly (the panel blocks page JS until
    //     tapped), so assert the shell's UIDelegate implements all three —
    //     that is the exact condition under which WebKit shows the dialogs.
    id<WKUIDelegate> uiDelegate = self.webview.UIDelegate;
    XCTAssertNotNil(uiDelegate, @"WKWebView.UIDelegate must be set for JS dialogs");
    XCTAssertTrue([uiDelegate respondsToSelector:@selector(webView:runJavaScriptAlertPanelWithMessage:initiatedByFrame:completionHandler:)],
        @"UIDelegate lacks alert panel handler — window.alert() would silently no-op");
    XCTAssertTrue([uiDelegate respondsToSelector:@selector(webView:runJavaScriptConfirmPanelWithMessage:initiatedByFrame:completionHandler:)],
        @"UIDelegate lacks confirm panel handler — window.confirm() would silently return undefined");
    XCTAssertTrue([uiDelegate respondsToSelector:@selector(webView:runJavaScriptTextInputPanelWithPrompt:defaultText:initiatedByFrame:completionHandler:)],
        @"UIDelegate lacks prompt panel handler — window.prompt() would silently return null");
    NSLog(@"%@ UIDelegate JS dialog handlers present: %@", kCompatDiag, NSStringFromClass([uiDelegate class]));

    // --- DOM surface on the runtime DOM ---
    // The bundled customJS is now a no-op comment: the shell no longer
    // replaces window.open, cancels non-ani.pm anchor clicks, or deletes
    // popup/popunder-named elements. Record what actually exists on the live
    // site so a reintroduced name-based removal would be visible here.
    __block NSString *dom = nil;
    [self runJS:@"JSON.stringify({"
        "popupEls: document.querySelectorAll('[class*=\"popup\"],[id*=\"popup\"],[class*=\"popunder\"],[id*=\"popunder\"]').length,"
        "jsAnchors: document.querySelectorAll('a[href^=\"javascript:\"]').length,"
        "mailtoAnchors: document.querySelectorAll('a[href^=\"mailto:\"]').length,"
        "blankAnchors: document.querySelectorAll('a[target=\"_blank\"]').length,"
        "videos: document.querySelectorAll('video').length,"
        "forms: document.querySelectorAll('form').length"
        "})" handler:^(NSString *r, NSError *e){ dom = r; }];
    NSLog(@"%@ live-site DOM surface: %@", kCompatDiag, dom);
    XCTAssertTrue([dom hasPrefix:@"{"], @"DOM probe failed: %@", dom);
}

// The shell must not own page navigation. This runs against the real page and
// inspects exactly what the app injected into it.
- (void)test_21_injectedScriptsDoNotTakeOverPageNavigation
{
    [self waitForWebviewWithTimeout:30];
    XCTAssertNotNil(self.webview);
    [self waitForShellSettledWithTimeout:60 line:__LINE__];

    WKUserContentController *controller = self.webview.configuration.userContentController;
    XCTAssertNotNil(controller, @"the shell must expose a user content controller");
    NSArray<WKUserScript *> *scripts = controller.userScripts;
    NSLog(@"%@ injected user scripts: %lu", kCompatDiag, (unsigned long)scripts.count);

    NSArray<NSString *> *forbidden = @[@"window.open",
                                      @"preventDefault",
                                      @"stopPropagation",
                                      @"querySelectorAll",
                                      @"elementFromPoint",
                                      @"addEventListener('click'",
                                      @"addEventListener(\"click\""];
    for (WKUserScript *script in scripts) {
        NSString *source = script.source ?: @"";
        for (NSString *pattern in forbidden) {
            XCTAssertEqual([source rangeOfString:pattern].location, NSNotFound,
                @"an injected script contains '%@': the shell must not replace window.open, "
                @"cancel page clicks, or delete page elements", pattern);
        }
    }

    // window.open on the live page must still be the platform implementation.
    // A shell wrapper (the classic popup-blocker injection) would stringify as
    // its own JS source instead of "[native code]".
    __block NSString *openKind = nil;
    [self runJS:@"(function(){ try { return String(window.open).indexOf('[native code]') >= 0 ? 'native' : String(window.open).slice(0, 120); } catch(e) { return 'error:' + e; } })()"
        handler:^(NSString *r, NSError *e){ openKind = r; }];
    NSLog(@"%@ window.open implementation: %@", kCompatDiag, openKind);
    XCTAssertEqualObjects(openKind, @"native",
        @"window.open must be the browser implementation, not a shell replacement: %@", openKind);

    // No content rule lists are installed by the app: blocking page resources
    // is not the shell's job.
    XCTAssertNil(NSClassFromString(@"LEANContentBlocker"));
    XCTAssertNil(NSClassFromString(@"LEANPopupGuard"));
}

@end
