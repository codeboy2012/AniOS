//
//  LEANWindowManager.m
//  Median
//
//  Created by Mahusai on 2/9/24.
//  Copyright © 2024 GoNative.io LLC. All rights reserved.
//

#import "LEANWindowsManager.h"
#import <SafariServices/SafariServices.h>
#import "GonativeIO-Swift.h"
#import "LEANContentBlocker.h"

@interface LEANPopupViewController : UIViewController
@property (copy) void (^closeAction)(void);
@end
@implementation LEANPopupViewController
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.navigationController.isBeingDismissed || self.isBeingDismissed) self.closeAction();
}
@end

@interface LEANWindowsManager()<SFSafariViewControllerDelegate, WKNavigationDelegate, WKUIDelegate>
@property (weak, nonatomic) LEANWebViewController *wvc;
@property WKWebView *popupWebView;
@property UINavigationController *popupNavigationController;
@property NSMutableSet<NSString *> *approvedPopupOrigins;
@property NSURL *pendingPopupURL;
@property BOOL popupPresentationPending;
@property BOOL loadInitialRequestAfterPresentation;
@property (copy) void (^pendingNavigationDecisionHandler)(WKNavigationActionPolicy);
@property UIAlertController *pendingNavigationAlert;
@end

@implementation LEANWindowsManager

- (instancetype)initWithWvc:(LEANWebViewController *)wvc {
    self = [super init];
    if (self) {
        self.wvc = wvc;
    }
    return self;
}

- (void)openUrl:(NSURL *)url mode:(NSString *)mode {
    [self openUrl:url mode:mode isUserInitiated:NO];
}

- (void)openUrl:(NSURL *)url mode:(NSString *)mode isUserInitiated:(BOOL)isUserInitiated {
    (void)isUserInitiated;
    if ([mode isEqualToString:@"blocked"]) {
        // Configured blocked rules are terminal. Never re-enter
        // handleNewWindowRequest, which would run the same rule recursively,
        // or let a user-initiated flag bypass an explicit block.
        NSLog(@"[Navigation] request blocked by configured policy (destination redacted)");
        return;
    }
    if ([mode isEqualToString:@"internal"]) {
        [self.wvc loadUrl:url];
        return;
    }
    
    if ([mode isEqualToString:@"appbrowser"]) {
        SFSafariViewController *vc = [[SFSafariViewController alloc] initWithURL:url];
        vc.delegate = self;
        [self.wvc presentViewController:vc animated:YES completion:nil];
        return;
    }
    
    if ([mode isEqualToString:@"external"]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        });
        return;
    }
    
    NSURLRequest *request = [NSURLRequest requestWithURL:url];
    [self.wvc handleNewWindowRequest:request initialWebview:nil];
}

#pragma mark - Bounded popup lifecycle

- (NSString *)originForURL:(NSURL *)url {
    NSString *scheme = url.scheme.lowercaseString;
    NSString *host = url.host.lowercaseString;
    if (scheme.length == 0 || host.length == 0) return nil;
    if ([host containsString:@":"] && ![host hasPrefix:@"["]) host = [NSString stringWithFormat:@"[%@]", host];
    NSNumber *port = url.port;
    if (([scheme isEqualToString:@"https"] && port.integerValue == 443) ||
        ([scheme isEqualToString:@"http"] && port.integerValue == 80)) port = nil;
    return port ? [NSString stringWithFormat:@"%@://%@:%@", scheme, host, port] : [NSString stringWithFormat:@"%@://%@", scheme, host];
}

- (WKWebView *)createApprovedPopupWithConfiguration:(WKWebViewConfiguration *)configuration request:(NSURLRequest *)request loadRequest:(BOOL)loadRequest {
    if (!configuration || !request.URL || self.popupWebView || self.wvc.presentedViewController) return nil;
    if (loadRequest && (![request.URL.scheme.lowercaseString isEqualToString:@"http"] && ![request.URL.scheme.lowercaseString isEqualToString:@"https"])) return nil;
    if (!loadRequest && ![@[@"http", @"https"] containsObject:request.URL.scheme.lowercaseString] && ![request.URL.absoluteString isEqualToString:@"about:blank"]) return nil;
    if (loadRequest && ![self originForURL:request.URL]) return nil;
    if (!loadRequest && request.URL.host.length == 0 && ![request.URL.absoluteString isEqualToString:@"about:blank"]) return nil;
    self.loadInitialRequestAfterPresentation = loadRequest;

    // Keep WebKit's supplied process pool, website data store and preferences,
    // while isolating page scripts from Ani's privileged native handlers.
    WKUserContentController *isolatedController = [[WKUserContentController alloc] init];
    configuration.userContentController = isolatedController;

    WKWebView *popup = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
    popup.navigationDelegate = self;
    popup.UIDelegate = self;
    popup.allowsBackForwardNavigationGestures = YES;
    self.popupWebView = popup;
    self.approvedPopupOrigins = [NSMutableSet set];
    self.pendingPopupURL = request.URL;
    if ([request.URL.host.lowercaseString isEqualToString:@"ani.pm"] || [request.URL.host.lowercaseString hasSuffix:@".ani.pm"]) {
        NSString *origin = [self originForURL:request.URL];
        if (origin) [self.approvedPopupOrigins addObject:origin];
    }
    [[LEANContentBlocker shared] applyToWebView:popup];

    LEANPopupViewController *vc = [[LEANPopupViewController alloc] init];
    vc.view.backgroundColor = UIColor.systemBackgroundColor;
    vc.title = @"Website window";
    vc.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePopup)];
    vc.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Retry" style:UIBarButtonItemStylePlain target:self action:@selector(retryPopup)];
    __weak typeof(self) weakSelf = self;
    vc.closeAction = ^{ [weakSelf closePopup]; };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    self.popupNavigationController = nav;
    self.popupPresentationPending = YES;
    [self.wvc presentViewController:nav animated:YES completion:^{
        self.popupPresentationPending = NO;
        if (self.popupWebView != popup) {
            // closePopup ran while this transition was still in flight. UIKit
            // ignores a dismiss issued mid-transition, so perform it now that
            // the presentation has completed — otherwise the window is left on
            // screen with no way to close it.
            [nav dismissViewControllerAnimated:YES completion:nil];
            return;
        }
        popup.frame = vc.view.bounds;
        popup.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [vc.view addSubview:popup];
        // A native manager may have created this view for a user-confirmed
        // recovery request. WebKit-created windows load their action instead.
        if (self.loadInitialRequestAfterPresentation && request.URL) [popup loadRequest:request];
        self.loadInitialRequestAfterPresentation = NO;
        [self presentPendingNavigationAlertIfNeeded];
    }];
    return popup;
}

- (void)retryPopup {
    if (self.popupPresentationPending) return;
    NSString *current = self.popupWebView.URL.absoluteString;
    if (current.length && ![current isEqualToString:@"about:blank"]) [self.popupWebView reload];
    else if (self.pendingPopupURL) [self.popupWebView loadRequest:[NSURLRequest requestWithURL:self.pendingPopupURL]];
}

- (void)closePopup {
    if (self.pendingNavigationDecisionHandler) {
        self.pendingNavigationDecisionHandler(WKNavigationActionPolicyCancel);
        self.pendingNavigationDecisionHandler = nil;
    }
    [self.pendingNavigationAlert dismissViewControllerAnimated:NO completion:nil];
    self.pendingNavigationAlert = nil;

    WKWebView *popup = self.popupWebView;
    if (popup) {
        [popup stopLoading];
        popup.navigationDelegate = nil;
        popup.UIDelegate = nil;
        [popup.configuration.userContentController removeAllScriptMessageHandlers];
        [popup.configuration.userContentController removeAllUserScripts];
        [popup.configuration.userContentController removeAllContentRuleLists];
    }

    UINavigationController *nav = self.popupNavigationController;
    BOOL presentationInFlight = self.popupPresentationPending;
    self.popupWebView = nil;
    self.popupNavigationController = nil;
    self.approvedPopupOrigins = nil;
    self.pendingPopupURL = nil;
    self.popupPresentationPending = NO;
    self.loadInitialRequestAfterPresentation = NO;
    self.pendingNavigationDecisionHandler = nil;

    // Dismiss even when no web view was attached: a window whose presentation
    // is still in flight, or one already torn down, must not be left on screen
    // with no reachable way to close it. When the transition is in flight the
    // presentation completion performs the dismissal instead.
    if (nav && !presentationInFlight) [nav dismissViewControllerAnimated:YES completion:nil];
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    if (webView != self.popupWebView) { decisionHandler(WKNavigationActionPolicyCancel); return; }
    NSURL *url = action.request.URL;
    if (!url) { decisionHandler(WKNavigationActionPolicyCancel); return; }
    NSString *scheme = url.scheme.lowercaseString;
    BOOL blank = [url.absoluteString isEqualToString:@"about:blank"];
    BOOL safe = [@[@"https", @"http"] containsObject:scheme] && url.host.length > 0;
    if (blank) { decisionHandler(WKNavigationActionPolicyAllow); return; }
    if (!safe) { decisionHandler(WKNavigationActionPolicyCancel); return; }
    if (action.targetFrame == nil) {
        decisionHandler(WKNavigationActionPolicyCancel);
        return; // the managed browser does not permit chained windows
    }

    NSString *origin = [self originForURL:url];
    if (action.targetFrame.isMainFrame && origin && [self.approvedPopupOrigins containsObject:origin]) {
        self.pendingPopupURL = url;
        decisionHandler(WKNavigationActionPolicyAllow);
        return;
    }

    // Ask before each new top-level origin. A redirect or link to a different
    // site is not silently authorized by consent for the previous host.
    if (!action.targetFrame.isMainFrame || self.pendingNavigationDecisionHandler || self.pendingNavigationAlert || !origin) {
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }
    self.pendingPopupURL = url;
    self.pendingNavigationDecisionHandler = decisionHandler;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Open website window?"
        message:[NSString stringWithFormat:@"Ani will open %@ in a separate in-app window without native bridge access. Screen Time restrictions remain active.", origin]
        preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Keep blocked" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        typeof(self) self = weakSelf;
        if (!self) return;
        void (^handler)(WKNavigationActionPolicy) = self.pendingNavigationDecisionHandler;
        self.pendingNavigationDecisionHandler = nil;
        self.pendingNavigationAlert = nil;
        if (handler) handler(WKNavigationActionPolicyCancel);
        [self closePopup];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Open this site" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        typeof(self) self = weakSelf;
        if (!self) return;
        [self.approvedPopupOrigins addObject:origin];
        void (^handler)(WKNavigationActionPolicy) = self.pendingNavigationDecisionHandler;
        self.pendingNavigationDecisionHandler = nil;
        self.pendingNavigationAlert = nil;
        if (handler) handler(WKNavigationActionPolicyAllow);
    }]];
    self.pendingNavigationAlert = alert;
    [self presentPendingNavigationAlertIfNeeded];
}

- (void)presentPendingNavigationAlertIfNeeded {
    if (!self.pendingNavigationAlert || !self.popupNavigationController || self.popupNavigationController.presentedViewController) return;
    if (self.popupNavigationController.viewIfLoaded.window) {
        [self.popupNavigationController.topViewController presentViewController:self.pendingNavigationAlert animated:YES completion:nil];
    }
}

- (WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration forNavigationAction:(WKNavigationAction *)action windowFeatures:(WKWindowFeatures *)features {
    (void)webView;
    (void)configuration;
    (void)action;
    (void)features;
    return nil; // one managed window only; popup chains cannot multiply views
}

- (void)webViewDidClose:(WKWebView *)webView {
    if (webView == self.popupWebView) [self closePopup];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (webView != self.popupWebView || !self.popupNavigationController || ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled)) return;
    self.popupNavigationController.topViewController.title = @"Could not load — Retry or Done";
    NSLog(@"[PopupGuard] managed window load failed domain=%@ code=%ld", error.domain, (long)error.code);
}
- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self webView:webView didFailProvisionalNavigation:navigation withError:error];
}
- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation {
    if (webView == self.popupWebView && self.popupNavigationController) self.popupNavigationController.topViewController.title = @"Website window";
}
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (webView == self.popupWebView && self.popupNavigationController) self.popupNavigationController.topViewController.title = @"Website window";
}

#pragma mark - SFSafariViewControllerDelegate
- (void)safariViewControllerDidFinish:(SFSafariViewController *)controller {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self.wvc runJavascriptWithCallback:@"median_appbrowser_closed" data:nil];
    });
}

@end
