//
//  LEANPopupNavigationDiagnostics.m
//  AniTests
//
//  New-window behavior of the shell, exercised inside the real app against a
//  live ani.pm-origin fixture.
//
//  Contract being verified (see LEANWebViewController
//  webView:createWebViewWithConfiguration:forNavigationAction:windowFeatures:
//  and LEANWindowsManager):
//
//   1. `target="_blank"` links and script window.open() both produce a real
//      secondary WKWebView through WebKit's UIDelegate — the shell does not
//      cancel, reroute or drop them.
//   2. The window is built from the configuration WebKit supplied: same
//      process pool and website data store (cookies/auth carry over), but no
//      app native bridge scripts.
//   3. There is no per-origin consent prompt and no rate limit; the only
//      thing that is refused is a non-web URL scheme.
//   4. Closing is deterministic and idempotent, and the main page stays
//      interactive through window creation, load failure and close.
//
//  Deliberately NOT asserted: that synthetic JavaScript clicks count as
//  trusted user activation. WebKit owns that judgement; the shell no longer
//  consults it, so the tests drive the real page and observe the real
//  delegate outcome instead of faking a gesture.
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import "LEANWebViewController.h"
#import "LEANWindowsManager.h"

// The manager's delegate conformance lives in its implementation file, so the
// methods the tests drive directly are declared here.
@interface LEANWindowsManager (PopupDiagnostics) <WKNavigationDelegate, WKUIDelegate>
- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error;
- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation;
@end

@interface LEANWebViewController (PopupDiagnostics)
- (void)showWebview;
- (void)hideWebview;
- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error;
@end

static NSString * const kPopupDiag = @"[PopupDiag]";

@interface LEANPopupNavigationDiagnostics : XCTestCase
@property LEANWebViewController *shell;
@property WKWebView *webView;
@property NSString *originalURL;
@end

@implementation LEANPopupNavigationDiagnostics

- (void)setUp {
    [super setUp];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:60];
    do {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (![window.rootViewController respondsToSelector:@selector(contentViewController)]) continue;
                UINavigationController *nav = [window.rootViewController valueForKey:@"contentViewController"];
                if ([nav.topViewController isKindOfClass:LEANWebViewController.class]) self.shell = (id)nav.topViewController;
            }
        }
        self.webView = [self.shell valueForKey:@"wkWebview"];
        if (self.webView) break;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
    } while (deadline.timeIntervalSinceNow > 0);
    XCTAssertNotNil(self.webView);
    self.originalURL = self.webView.URL.absoluteString ?: @"https://ani.pm/";
    [self.shell showWebview];
}

- (void)tearDown {
    LEANWindowsManager *manager = [self.shell valueForKey:@"windowsManager"];
    [manager closePopup];
    // A window left presented would detach the shell's web view for every test
    // that runs afterwards, so the teardown waits for the dismissal to land.
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
    while (self.shell.presentedViewController && deadline.timeIntervalSinceNow > 0) {
        [manager closePopup];
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    }
    [self.shell loadUrl:[NSURL URLWithString:self.originalURL]];
    [super tearDown];
}

#pragma mark - helpers

- (LEANWindowsManager *)manager {
    return [self.shell valueForKey:@"windowsManager"];
}

- (WKWebView *)popup {
    return [self.manager valueForKey:@"popupWebView"];
}

- (id)js:(NSString *)source {
    XCTestExpectation *done = [self expectationWithDescription:@"JavaScript result"];
    __block id value;
    [self.webView evaluateJavaScript:source completionHandler:^(id result, NSError *error) {
        XCTAssertNil(error);
        value = result;
        [done fulfill];
    }];
    [self waitForExpectations:@[done] timeout:30];
    return value;
}

- (id)js:(NSString *)source inWebView:(WKWebView *)webView {
    XCTestExpectation *done = [self expectationWithDescription:@"JavaScript result (secondary window)"];
    __block id value;
    [webView evaluateJavaScript:source completionHandler:^(id result, NSError *error) {
        XCTAssertNil(error);
        value = result;
        [done fulfill];
    }];
    [self waitForExpectations:@[done] timeout:30];
    return value;
}

- (void)loadFixture:(NSString *)body {
    // The fixture is loaded into the shell's own live web view. On a cold or
    // starved CI simulator the WebContent process can take tens of seconds to
    // launch (a 35s launch has been observed), and a site-initiated reload can
    // briefly clobber the fixture. Bounded retries make the fixture
    // establishment robust without weakening the assertion: if the fixture
    // never becomes ready, the test still fails.
    NSDate *overall = [NSDate dateWithTimeIntervalSinceNow:120];
    NSString *readyJS = nil;
    while (overall.timeIntervalSinceNow > 0) {
        NSString *token = NSUUID.UUID.UUIDString;
        [self.webView stopLoading];
        [self.webView loadHTMLString:[NSString stringWithFormat:@"<!doctype html><meta name='viewport' content='width=device-width,initial-scale=1,viewport-fit=cover'><body>%@<script>window.fixtureReady='%@';</script></body>", body, token] baseURL:[NSURL URLWithString:@"https://ani.pm/"]];
        readyJS = [NSString stringWithFormat:@"window.fixtureReady==='%@'", token];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:20];
        while (deadline.timeIntervalSinceNow > 0) {
            if ([[self js:readyJS] boolValue]) break;
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
        }
        [self.shell showWebview];
        if ([[self js:readyJS] boolValue]) return;
    }
    XCTAssertEqualObjects([self js:readyJS], @YES, @"fixture could not be established");
}

- (WKWebView *)waitForPopupWithTimeout:(NSTimeInterval)timeout {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (deadline.timeIntervalSinceNow > 0 && ![self popup]) {
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
    }
    return [self popup];
}

- (void)waitForNoModalWithTimeout:(NSTimeInterval)timeout {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (self.shell.presentedViewController && deadline.timeIntervalSinceNow > 0) {
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    }
}

#pragma mark - tests

- (void)test_70_targetBlankLinkOpensARealSecondaryWindow {
    [self loadFixture:@"<a id='new-window' href='https://ani.pm/watch/episode' target='_blank'>Open episode</a>"];
    XCTAssertNil(self.popup);
    NSInteger windowsBefore = LEANWebViewController.currentWindows;

    [self js:@"document.querySelector('#new-window').click(); true"];
    WKWebView *popup = [self waitForPopupWithTimeout:15];
    XCTAssertNotNil(popup, @"a target=_blank link must produce a real secondary WKWebView");

    // Delegate relationships and window configuration come from WebKit/the shell.
    XCTAssertEqual(popup.navigationDelegate, self.manager);
    XCTAssertEqual(popup.UIDelegate, self.manager);
    XCTAssertEqual(popup.configuration.websiteDataStore, self.webView.configuration.websiteDataStore,
                   @"the window must share the shell's persistent data store so cookies/auth carry over");
    XCTAssertTrue(popup.configuration.websiteDataStore.isPersistent);
    XCTAssertEqual(popup.configuration.userContentController.userScripts.count, 0,
                   @"the site-opened window must not get the app's native bridge scripts");

    // The window is a window, not an extra shell in the navigation stack.
    XCTAssertEqual(LEANWebViewController.currentWindows, windowsBefore);
    XCTAssertTrue(self.webView.userInteractionEnabled);

    // Presented as a closable window; never as a consent prompt.
    XCTAssertTrue([self.shell.presentedViewController isKindOfClass:[UINavigationController class]]);
    XCTAssertFalse([self.shell.presentedViewController isKindOfClass:[UIAlertController class]],
                   @"opening a window must not be gated behind a modal consent alert");
    NSLog(@"%@ target=_blank -> secondary WKWebView (%@), shared persistent store, no bridge scripts",
          kPopupDiag, NSStringFromClass([popup class]));
}

- (void)test_71_scriptWindowOpenIsNotSuppressed {
    [self loadFixture:@"<div id='host'>host</div>"];
    XCTAssertNil(self.popup);

    // Script-opened window with no user activation. The shell does not consult
    // a gesture heuristic any more, so WebKit's request must reach the delegate.
    [self js:@"window.openResult = String(window.open('https://ani.pm/watch/script-opened','_blank')); true"];
    WKWebView *popup = [self waitForPopupWithTimeout:15];
    XCTAssertNotNil(popup, @"window.open() must not be turned into a dropped request");
    XCTAssertNotEqualObjects([self js:@"window.openResult"], @"null",
                             @"window.open() must not be nulled out (javaScriptCanOpenWindowsAutomatically)");
    XCTAssertTrue([popup.configuration.preferences javaScriptCanOpenWindowsAutomatically]);
    XCTAssertTrue(self.webView.userInteractionEnabled);
    NSLog(@"%@ script window.open -> %@ (window.openResult=%@, no gesture gate)",
          kPopupDiag, popup ? @"real window" : @"none", [self js:@"window.openResult"]);
}

- (void)test_72_popupNamedPageElementsAndTapsSurvive {
    [self loadFixture:@"<div id='settings-popup'>legitimate menu</div><a id='link' href='#next'>Next</a><button onclick='window.taps=(window.taps||0)+1'>Tap</button>"];
    [self js:@"document.querySelector('#link').click(); true"];
    XCTAssertEqualObjects([self js:@"location.hash"], @"#next");
    XCTAssertEqualObjects([self js:@"!!document.querySelector('#settings-popup')"], @YES,
                          @"the shell must not delete elements whose name looks like a popup");
    XCTAssertTrue(self.webView.userInteractionEnabled);
    [self js:@"document.querySelector('button').click(); true"];
    XCTAssertEqualObjects([self js:@"window.taps"], @1, @"page stays interactive");
}

- (void)test_73_onlyTheUrlSchemeIsPoliced {
    LEANWindowsManager *manager = self.manager;
    WKWebViewConfiguration *configuration = [self.shell newPopupWebViewConfiguration];

    // Non-web schemes are refused instead of being executed or handed to the
    // system. No window may be allocated for any of them.
    for (NSString *raw in @[@"javascript:alert(1)",
                            @"file:///etc/passwd",
                            @"data:text/html,<h1>x</h1>",
                            @"blob:https://ani.pm/0000",
                            @"tel:+15551234",
                            @"myapp://do/thing"]) {
        NSURLRequest *request = [NSURLRequest requestWithURL:[NSURL URLWithString:raw]];
        XCTAssertNil([manager createPopupWebViewWithConfiguration:configuration request:request loadRequest:NO],
                     @"%@ must not open a window", raw);
    }
    XCTAssertNil(self.popup);

    // Ordinary web destinations and WebKit's about:blank handshake are hosted.
    NSURLRequest *blank = [NSURLRequest requestWithURL:[NSURL URLWithString:@"about:blank"]];
    XCTAssertNotNil([manager createPopupWebViewWithConfiguration:configuration request:blank loadRequest:NO]);
    XCTAssertNotNil(self.popup);
    [manager closePopup];
    [self waitForNoModalWithTimeout:10];

    NSURLRequest *http = [NSURLRequest requestWithURL:[NSURL URLWithString:@"http://example.com/plain"]];
    XCTAssertNotNil([manager createPopupWebViewWithConfiguration:configuration request:http loadRequest:NO],
                    @"plain HTTP/HTTPS destinations are ordinary web navigation");
    [manager closePopup];
    [self waitForNoModalWithTimeout:10];
    NSLog(@"%@ only non-web schemes are refused; about:blank and http/https are hosted", kPopupDiag);
}

- (void)test_74_noConsentPromptOrRateLimitMachineryRemains {
    LEANWindowsManager *manager = self.manager;

    // The removed policy surface must be gone, not merely unused. The KVC
    // probes below are only safe if these selectors truly do not exist.
    XCTAssertFalse([manager respondsToSelector:NSSelectorFromString(@"presentPendingNavigationAlertIfNeeded")]);
    XCTAssertFalse([manager respondsToSelector:NSSelectorFromString(@"createApprovedPopupWithConfiguration:request:loadRequest:")]);
    XCTAssertNil(NSClassFromString(@"LEANPopupGuard"));

    // Opening a window presents the window and nothing else. Runs several
    // times in a row to show there is no rolling rate limit.
    for (NSInteger i = 0; i < 3; i++) {
        [manager closePopup];
        [self waitForNoModalWithTimeout:10];
        WKWebView *popup = [manager createPopupWebViewWithConfiguration:[self.shell newPopupWebViewConfiguration]
                                                                 request:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://ani.pm/watch/repeat"]]
                                                             loadRequest:NO];
        XCTAssertNotNil(popup, @"window creation must not be rate limited (attempt %ld)", (long)i + 1);
        XCTAssertFalse([self.shell.presentedViewController isKindOfClass:[UIAlertController class]]);
    }
}

- (void)test_75_windowCloseIsDeterministicAndIdempotent {
    LEANWindowsManager *manager = self.manager;
    WKWebView *popup = [manager createPopupWebViewWithConfiguration:[self.shell newPopupWebViewConfiguration]
                                                            request:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://ani.pm/watch/closeme"]]
                                                        loadRequest:NO];
    XCTAssertNotNil(popup);

    [manager closePopup];
    [manager closePopup]; // second close must be harmless
    XCTAssertNil(self.popup);
    XCTAssertNil(popup.navigationDelegate);
    XCTAssertNil(popup.UIDelegate);
    [self waitForNoModalWithTimeout:10];
    XCTAssertNil(self.shell.presentedViewController, @"the window must never be stranded on screen");
    XCTAssertTrue(self.webView.userInteractionEnabled);
    XCTAssertEqualObjects([self js:@"1+1"], @2, @"main page still executes JavaScript after a window closes");
    NSLog(@"%@ double close tore the window down and left no modal on screen", kPopupDiag);
}

- (void)test_76_windowSurvivesFailureAndStaysClosable {
    LEANWindowsManager *manager = self.manager;
    WKWebView *popup = [manager createPopupWebViewWithConfiguration:[self.shell newPopupWebViewConfiguration]
                                                            request:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://ani.pm/watch/flaky"]]
                                                        loadRequest:NO];
    XCTAssertNotNil(popup);

    NSError *failure = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCannotFindHost userInfo:nil];
    [manager webView:popup didFailProvisionalNavigation:nil withError:failure];
    XCTAssertEqual(self.popup, popup, @"a failed load must not tear the window down");
    XCTAssertNotNil(self.shell.presentedViewController);

    // Cancellation is not a failure state for the window.
    NSError *cancelled = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil];
    [manager webView:popup didFailProvisionalNavigation:nil withError:cancelled];
    XCTAssertEqual(self.popup, popup);

    // A later successful commit restores the normal title, and the window is
    // still closable.
    [manager webView:popup didCommitNavigation:nil];
    [manager closePopup];
    [self waitForNoModalWithTimeout:10];
    XCTAssertNil(self.popup);
    XCTAssertNil(self.shell.presentedViewController);
    NSLog(@"%@ window survived load failure/cancellation and stayed closable", kPopupDiag);
}

- (void)test_77_chainedWindowRequestsDoNotMultiplyOrTearDownWindows {
    [self loadFixture:@"<a id='first' href='https://ani.pm/watch/first' target='_blank'>first</a>"];
    [self js:@"document.querySelector('#first').click(); true"];
    WKWebView *popup = [self waitForPopupWithTimeout:30];
    XCTAssertNotNil(popup);

    // A window request raised from inside the managed window.
    NSString *token = NSUUID.UUID.UUIDString;
    [popup loadHTMLString:[NSString stringWithFormat:@"<!doctype html><body><a id='chained' href='https://ani.pm/watch/chained' target='_blank'>chained</a><script>window.fixtureReady='%@';</script></body>", token]
                 baseURL:[NSURL URLWithString:@"https://ani.pm/"]];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:45];
    while (deadline.timeIntervalSinceNow > 0) {
        if ([[self js:[NSString stringWithFormat:@"window.fixtureReady==='%@'", token] inWebView:popup] boolValue]) break;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
    }
    [self js:@"document.querySelector('#chained').click(); true" inWebView:popup];

    // The shell hosts one window and follows the destination in place: the
    // window object is unchanged, not multiplied and not discarded.
    NSDate *settle = [NSDate dateWithTimeIntervalSinceNow:3];
    while (settle.timeIntervalSinceNow > 0) {
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
    }
    XCTAssertEqual(self.popup, popup, @"the existing window must survive a chained window request");
    XCTAssertTrue(self.webView.userInteractionEnabled, @"the main page stays usable");
    NSLog(@"%@ chained window request followed in place, windows=%ld",
          kPopupDiag, (long)LEANWebViewController.currentWindows);
}

- (void)test_78_explicitConfiguredBlockRuleStillApplies {
    LEANWindowsManager *manager = self.manager;
    [manager openUrl:[NSURL URLWithString:@"https://outside.example/path"] mode:@"blocked" isUserInitiated:YES];
    XCTAssertNil(self.popup);
    XCTAssertNil(self.shell.presentedViewController);
}

- (void)test_79_cancellationFollowedByRetryDoesNotKeepLoadingState {
    [self loadFixture:@"<button id='control' onclick='window.tapped=true'>Control</button>"];
    [self.shell hideWebview];
    XCTAssertTrue(self.webView.userInteractionEnabled, @"loading never blocks existing page touches");
    [self.shell webView:self.webView didFailProvisionalNavigation:nil withError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil]];
    XCTAssertTrue(self.webView.userInteractionEnabled);
    XCTAssertNil([self.shell valueForKey:@"timer"]);
    [self js:@"document.querySelector('#control').click();true"];
    XCTAssertEqualObjects([self js:@"window.tapped"], @YES);
    [self loadFixture:@"<button id='retry' onclick='window.retried=true'>Retry</button>"];
    [self js:@"document.querySelector('#retry').click();true"];
    XCTAssertEqualObjects([self js:@"window.retried"], @YES);
}

@end
