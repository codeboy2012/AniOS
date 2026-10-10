//
//  LEANScreenTimeDiagnostics.m
//  AniTests
//
//  Screen Time classification diagnostics for WKWebView. These tests verify
//  only public, observable platform state; they do not claim attribution or
//  simulate guardian-managed settings that XCTest cannot control.
//

#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import "LEANScreenTimeReporter.h"

static NSString * const kSTDiag = @"[ScreenTimeDiag]";

@interface LEANScreenTimeDiagnostics : XCTestCase
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) WKWebView *webview;
@end

@implementation LEANScreenTimeDiagnostics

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

- (void)waitForWebviewWithTimeout:(NSTimeInterval)timeout
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (deadline.timeIntervalSinceNow > 0 && !self.webview) {
        self.window = [self keyWindow];
        self.webview = [self firstWebviewInViewHierarchy:self.window] ?: [self firstWebviewInViewHierarchy:self.window.rootViewController.view];
        if (!self.webview) [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
    }
}

- (void)tearDown
{
    [super tearDown];
}

#pragma mark - tests

- (void)test_60_classificationDoesNotInferAttributionOrContentRestrictions
{
    WKWebViewConfiguration *configuration = [[WKWebViewConfiguration alloc] init];
    WKWebView *webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
    NSError *webKitError = [NSError errorWithDomain:WKErrorDomain code:105 userInfo:nil];
    NSDictionary *status = [[LEANScreenTimeReporter sharedReporter] diagnosticsForWebView:webView error:webKitError];

    XCTAssertEqualObjects(status[@"classification"], @"navigation-error-unclassified",
                           @"numeric WebKit errors are not treated as a Screen Time verdict");
    XCTAssertEqualObjects(status[@"usageAttribution"], @"not-observable-via-this-api");
    XCTAssertEqualObjects(status[@"contentRestrictions"], @"not-inferred-from-app-limit-status");
    XCTAssertEqualObjects(status[@"persistentWebsiteDataStore"], @YES);
    XCTAssertNil(status[@"url"], @"diagnostics must not include full browsing URLs");
}

- (void)test_61_appLimitStatusUsesOnlyThePublicWebKitSignal
{
    WKWebView *webView = [self firstWebviewInViewHierarchy:[self keyWindow].rootViewController.view];
    if (!webView) {
        WKWebViewConfiguration *configuration = [[WKWebViewConfiguration alloc] init];
        webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
    }
    NSDictionary *status = [[LEANScreenTimeReporter sharedReporter] diagnosticsForWebView:webView error:nil];
    if (@available(iOS 26.0, *)) {
        XCTAssertEqualObjects(status[@"appLimitStatusAvailable"], @YES);
        XCTAssertEqualObjects(status[@"classification"], webView.isBlockedByScreenTime ? @"website-app-limit" : @"no-app-limit-reported");
    } else {
        XCTAssertEqualObjects(status[@"appLimitStatusAvailable"], @NO);
        XCTAssertEqualObjects(status[@"classification"], @"app-limit-status-unavailable");
    }
    XCTAssertEqualObjects(status[@"contentRestrictions"], @"not-inferred-from-app-limit-status");
}

- (void)test_62_liveWKWebViewUsesPersistentStoreWithoutAttributionClaims
{
    [self waitForWebviewWithTimeout:60];
    XCTAssertNotNil(self.webview, @"live app WKWebView must exist");
    XCTAssertTrue(self.webview.configuration.websiteDataStore.isPersistent,
                  @"the app keeps the normal persistent data store for login/session behavior");

    NSDictionary *status = [[LEANScreenTimeReporter sharedReporter] diagnosticsForWebView:self.webview error:nil];
    XCTAssertEqualObjects(status[@"usageAttribution"], @"not-observable-via-this-api");
    XCTAssertEqualObjects(status[@"contentRestrictions"], @"not-inferred-from-app-limit-status");
    XCTAssertNil(status[@"url"]);
    NSLog(@"%@ public Screen Time status: %@", kSTDiag, status);
}


@end
