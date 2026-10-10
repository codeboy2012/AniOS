#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import "LEANWebViewController.h"
#import "LEANWindowsManager.h"
#import "LEANPopupGuard.h"
#import "LEANScreenTimeReporter.h"

@interface LEANWindowsManager (PopupDiagnostics)
- (NSString *)originForURL:(NSURL *)url;
@end

@interface LEANWebViewController (PopupDiagnostics) <WKUIDelegate, WKNavigationDelegate>
- (void)showWebview;
- (void)hideWebview;
- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error;
- (WKWebViewConfiguration *)newPopupWebViewConfiguration;
- (BOOL)shouldLoadRequest:(NSURLRequest *)request isMainFrame:(BOOL)isMainFrame isUserAction:(BOOL)isUserAction hideWebview:(BOOL)hideWebview windowOpen:(BOOL)windowOpen;
@end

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
    [[LEANPopupGuard shared] reset];
    [self.shell showWebview];
}

- (void)tearDown {
    [(LEANWindowsManager *)[self.shell valueForKey:@"windowsManager"] closePopup];
    [[LEANPopupGuard shared] reset];
    [self.shell loadUrl:[NSURL URLWithString:self.originalURL]];
    [super tearDown];
}

- (id)js:(NSString *)source {
    XCTestExpectation *done = [self expectationWithDescription:@"JavaScript result"];
    __block id value;
    [self.webView evaluateJavaScript:source completionHandler:^(id result, NSError *error) {
        XCTAssertNil(error);
        value = result;
        [done fulfill];
    }];
    [self waitForExpectations:@[done] timeout:15];
    return value;
}

- (void)loadFixture:(NSString *)body {
    NSString *token = NSUUID.UUID.UUIDString;
    [self.webView loadHTMLString:[NSString stringWithFormat:@"<!doctype html><meta name='viewport' content='width=device-width,initial-scale=1,viewport-fit=cover'><body>%@<script>window.fixtureReady='%@';</script></body>", body, token] baseURL:[NSURL URLWithString:@"https://ani.pm/"]];
    NSString *readyJS = [NSString stringWithFormat:@"window.fixtureReady==='%@'", token];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:15];
    while (deadline.timeIntervalSinceNow > 0) {
        if ([[self js:readyJS] boolValue]) break;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
    }
    XCTAssertEqualObjects([self js:readyJS], @YES);
    [self.shell showWebview];
}

- (void)test_70_scriptPopupBlockedWithoutAffectingPageTouches {
    [self loadFixture:@"<div id='gate'>Continue to watch</div><button id='content' onclick='window.tapped=true'>Content</button><script>window.tryInterstitial=()=>window.open('https://example.com/interstitial','_blank')</script>"];
    LEANWindowsManager *manager = [self.shell valueForKey:@"windowsManager"];
    NSInteger windowsBefore = LEANWebViewController.currentWindows;

    // Which native layer suppresses this depends on the shipped config.
    // `general.enableWindowOpen` is NO in appConfig.json, so WebKit cancels the
    // new-window action in decidePolicyForNavigationAction: and the request is
    // routed through handleNewWindowRequest:, where the configured
    // navigation.regexInternalExternal rule "Block All External URLs" rejects
    // it. LEANPopupGuard is consulted only when enableWindowOpen is YES
    // (covered by test_74/test_75 below). This test therefore asserts the
    // observable outcome — no popup view, no extra window, page still
    // interactive — instead of naming the deciding layer.
    [self js:@"window.tryInterstitial(); true"];
    XCTAssertNil([manager valueForKey:@"popupWebView"], @"untrusted script window must not allocate a popup");
    XCTAssertTrue(self.webView.userInteractionEnabled);
    XCTAssertEqual(LEANWebViewController.currentWindows, windowsBefore);
    XCTAssertEqualObjects([self js:@"document.querySelector('#gate').textContent"], @"Continue to watch");
    [self js:@"document.querySelector('#content').click(); true"];
    XCTAssertEqualObjects([self js:@"window.tapped"], @YES, @"page stays interactive after a blocked request");
}

- (void)test_71_userInitiatedWindowUsesBoundedIsolatedWebView {
    [self loadFixture:@"<a id='new-window' href='https://ani.pm/watch/episode' target='_blank'>Open episode</a>"];
    LEANWindowsManager *manager = [self.shell valueForKey:@"windowsManager"];
    WKWebView *popup = [manager createApprovedPopupWithConfiguration:[self.shell newPopupWebViewConfiguration]
                                                              request:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://ani.pm/watch/episode"]]
                                                         loadRequest:NO];
    XCTAssertNotNil(popup);
    XCTAssertEqual(popup.navigationDelegate, manager);
    XCTAssertEqual(popup.UIDelegate, manager);
    XCTAssertEqual(popup.configuration.websiteDataStore, self.webView.configuration.websiteDataStore);
    XCTAssertEqual(popup.configuration.processPool, self.webView.configuration.processPool);
    XCTAssertEqual(popup.configuration.userContentController.userScripts.count, 0, @"popup has no Ani bridge scripts");
    XCTAssertEqual(LEANWebViewController.currentWindows, 1, @"secondary popup does not add a root web controller");

    [manager closePopup];
    XCTAssertNil([manager valueForKey:@"popupWebView"]);
    XCTAssertNil(popup.navigationDelegate);
    XCTAssertNil(popup.UIDelegate);
    XCTAssertTrue(self.webView.userInteractionEnabled);
}

- (void)test_72_sameWindowAnchorAndPopupNamedPageElementsSurvive {
    [self loadFixture:@"<div id='settings-popup'>legitimate menu</div><a id='link' href='#next'>Next</a><button onclick='window.taps=(window.taps||0)+1'>Tap</button>"];
    [self js:@"document.querySelector('#link').click(); true"];
    XCTAssertEqualObjects([self js:@"location.hash"], @"#next");
    XCTAssertEqualObjects([self js:@"!!document.querySelector('#settings-popup')"], @YES);
    XCTAssertTrue(self.webView.userInteractionEnabled);
}

- (void)test_73_cancellationFollowedByRetryDoesNotKeepLoadingState {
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

- (void)test_74_popupRateLimitAndSchemePolicy {
    LEANPopupGuard *guard = [LEANPopupGuard shared];
    NSURL *firstParty = [NSURL URLWithString:@"https://ani.pm/child"];
    for (NSInteger i = 0; i < 5; i++) {
        XCTAssertEqual([guard decisionForRequestURL:firstParty isUserGesture:YES initiatorURL:nil], LEANPopupDecisionAllowNewWindow);
        [guard recordDecision:LEANPopupDecisionAllowNewWindow forRequestURL:firstParty];
    }
    XCTAssertEqual([guard decisionForRequestURL:firstParty isUserGesture:YES initiatorURL:nil], LEANPopupDecisionBlock);
    XCTAssertEqual([guard decisionForRequestURL:[NSURL URLWithString:@"javascript:alert(1)"] isUserGesture:YES initiatorURL:nil], LEANPopupDecisionBlock);
    XCTAssertEqual([guard decisionForRequestURL:[NSURL URLWithString:@"https://ads.example.com/popup"] isUserGesture:NO initiatorURL:nil], LEANPopupDecisionBlock);
}

- (void)test_75_explicitBlockRuleCannotBeBypassedByUserAction {
    LEANWindowsManager *manager = [self.shell valueForKey:@"windowsManager"];
    [manager openUrl:[NSURL URLWithString:@"https://outside.example/path"] mode:@"blocked" isUserInitiated:YES];
    XCTAssertNil([manager valueForKey:@"popupWebView"]);
    XCTAssertNil(self.shell.presentedViewController);
}

- (void)test_76_popupOriginComparisonIncludesSchemeAndPort {
    LEANWindowsManager *manager = [self.shell valueForKey:@"windowsManager"];
    NSString *httpsOrigin = [manager originForURL:[NSURL URLWithString:@"https://EXAMPLE.com/path"]];
    NSString *httpOrigin = [manager originForURL:[NSURL URLWithString:@"http://example.com:80/other"]];
    NSString *customPortOrigin = [manager originForURL:[NSURL URLWithString:@"https://example.com:8443/"]];
    XCTAssertEqualObjects(httpsOrigin, @"https://example.com");
    XCTAssertEqualObjects(httpOrigin, @"http://example.com");
    XCTAssertEqualObjects(customPortOrigin, @"https://example.com:8443");
    XCTAssertNotEqualObjects(httpsOrigin, httpOrigin);
}

- (void)test_77_screenTimeClassificationDoesNotInventRestrictions {
    NSError *navError = [NSError errorWithDomain:WKErrorDomain code:105 userInfo:nil];
    NSDictionary *failureStatus = [[LEANScreenTimeReporter sharedReporter] diagnosticsForWebView:self.webView error:navError];
    // A supplied navigation error is always classified as unclassified, on
    // every OS version: the reporter never turns a numeric WebKit error code
    // into a Screen Time verdict.
    XCTAssertEqualObjects(failureStatus[@"classification"], @"navigation-error-unclassified");
    XCTAssertEqualObjects(failureStatus[@"errorDomain"], WKErrorDomain);
    XCTAssertEqualObjects(failureStatus[@"errorCode"], @105);

    // With no error the classification reflects only the public App Limit
    // signal, or its documented absence on OS versions that do not expose it.
    NSDictionary *status = [[LEANScreenTimeReporter sharedReporter] diagnosticsForWebView:self.webView error:nil];
    if (@available(iOS 26.0, *)) {
        XCTAssertEqualObjects(status[@"classification"],
                              self.webView.isBlockedByScreenTime ? @"website-app-limit" : @"no-app-limit-reported");
    } else {
        XCTAssertEqualObjects(status[@"classification"], @"app-limit-status-unavailable");
    }
    XCTAssertEqualObjects(status[@"usageAttribution"], @"not-observable-via-this-api");
    XCTAssertEqualObjects(status[@"contentRestrictions"], @"not-inferred-from-app-limit-status");
    XCTAssertEqualObjects(status[@"persistentWebsiteDataStore"], @YES);
    XCTAssertNil(status[@"url"]);
}

@end
