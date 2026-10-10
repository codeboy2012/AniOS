//
//  LEANWindowManager.m
//  Median
//
//  Created by Mahusai on 2/9/24.
//  Copyright © 2024 GoNative.io LLC. All rights reserved.
//
//  Hosts the secondary window WebKit asked for.
//
//  The shell deliberately owns no popup policy: it does not suppress, rate
//  limit, reroute or gate new windows, because that is app-specific
//  interference with ordinary website behavior. This manager only:
//
//   * presents one closable, user-navigable window over the main view, built
//     from the configuration WebKit supplied (same process pool, website data
//     store and preferences) so cookies, storage and auth carry over;
//   * keeps the close path deterministic, so a window can never be stranded on
//     screen without a reachable way to dismiss it;
//   * rejects non-web schemes instead of handing them to the system;
//   * leaves the main page fully usable when a window loads, fails or closes.
//

#import "LEANWindowsManager.h"
#import <SafariServices/SafariServices.h>
#import "GonativeIO-Swift.h"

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
@property NSURL *pendingPopupURL;
@property BOOL popupPresentationPending;
@property BOOL loadInitialRequestAfterPresentation;
@end

@implementation LEANWindowsManager

- (instancetype)initWithWvc:(LEANWebViewController *)wvc {
    self = [super init];
    if (self) {
        self.wvc = wvc;
    }
    return self;
}

#pragma mark - Explicitly configured URL modes

- (void)openUrl:(NSURL *)url mode:(NSString *)mode {
    [self openUrl:url mode:mode isUserInitiated:NO];
}

- (void)openUrl:(NSURL *)url mode:(NSString *)mode isUserInitiated:(BOOL)isUserInitiated {
    (void)isUserInitiated;
    // These modes are only reachable from an explicit rule the app owner
    // configured. appConfig.json ships navigation.regexInternalExternal
    // inactive with an empty rule list, so no shipped configuration blocks,
    // redirects or hands an ordinary HTTP/HTTPS destination to the system.
    if ([mode isEqualToString:@"blocked"]) {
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

#pragma mark - The WebKit-requested window

- (WKWebView *)createPopupWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
                                           request:(NSURLRequest *)request
                                       loadRequest:(BOOL)loadRequest {
    NSURL *url = request.URL;
    if (!configuration || !url || self.popupWebView || self.wvc.presentedViewController) return nil;

    // WebKit may create the window on about:blank and issue the real request
    // immediately afterwards; anything else must be an ordinary web URL.
    BOOL blank = [url.absoluteString isEqualToString:@"about:blank"];
    if (!blank) {
        NSString *scheme = url.scheme.lowercaseString;
        if (![@[@"http", @"https"] containsObject:scheme] || url.host.length == 0) return nil;
    }
    self.loadInitialRequestAfterPresentation = loadRequest;
    self.pendingPopupURL = url;

    // Keep WebKit's process pool, website data store and preferences, but give
    // the window a clean user-content controller: the app's privileged native
    // bridge belongs to the main shell, not to a site-opened window.
    configuration.userContentController = [[WKUserContentController alloc] init];

    WKWebView *popup = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
    popup.navigationDelegate = self;
    popup.UIDelegate = self;
    popup.allowsBackForwardNavigationGestures = YES;
    popup.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.popupWebView = popup;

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
    // Present without animation: an animated presentation leaves a window of
    // time in which a dismiss request is silently dropped by UIKit, which
    // strands the window on screen with no reachable way to close it. The
    // managed window is opened to be closable, so a deterministic transition
    // is worth more than the slide-in.
    [self.wvc presentViewController:nav animated:NO completion:^{
        self.popupPresentationPending = NO;
        if (self.popupWebView != popup) {
            // closePopup ran while this presentation was in flight.
            [nav dismissViewControllerAnimated:NO completion:nil];
            return;
        }
        popup.frame = vc.view.bounds;
        popup.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [vc.view addSubview:popup];
        // A native caller may have created this view to host an explicit
        // request; a WebKit-created window loads its own navigation action.
        if (self.loadInitialRequestAfterPresentation && request.URL) [popup loadRequest:request];
        self.loadInitialRequestAfterPresentation = NO;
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
    self.popupWebView = nil;
    self.popupNavigationController = nil;
    self.pendingPopupURL = nil;
    self.popupPresentationPending = NO;
    self.loadInitialRequestAfterPresentation = NO;

    // Dismiss unconditionally and without animation, even when no web view was
    // attached: a stranding modal window is unrecoverable for the user, so the
    // dismissal must not depend on transition state.
    if (nav) [nav dismissViewControllerAnimated:NO completion:nil];
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    if (webView != self.popupWebView) { decisionHandler(WKNavigationActionPolicyCancel); return; }
    NSURL *url = action.request.URL;
    if (!url) { decisionHandler(WKNavigationActionPolicyCancel); return; }
    NSString *scheme = url.scheme.lowercaseString;
    BOOL blank = [url.absoluteString isEqualToString:@"about:blank"];
    BOOL safe = [@[@"https", @"http"] containsObject:scheme] && url.host.length > 0;
    if (!blank && !safe) {
        // javascript:, file:, data:, blob: and vendor app schemes are never
        // executed or handed to the system from inside the window.
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }

    if (action.targetFrame == nil && !blank) {
        // A chained window request from inside the managed window. The shell
        // hosts a single window, so follow the destination here instead of
        // discarding the navigation: the user still reaches the page they
        // asked for, and no window is left stranded.
        decisionHandler(WKNavigationActionPolicyCancel);
        NSURLRequest *request = action.request;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.popupWebView loadRequest:request];
        });
        return;
    }

    decisionHandler(WKNavigationActionPolicyAllow);
}

- (WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration forNavigationAction:(WKNavigationAction *)action windowFeatures:(WKWindowFeatures *)features {
    // The single managed window follows chained window requests in place
    // (see decidePolicyForNavigationAction:), so it never multiplies views.
    (void)webView; (void)configuration; (void)action; (void)features;
    return nil;
}

- (void)webViewDidClose:(WKWebView *)webView {
    if (webView == self.popupWebView) [self closePopup];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (webView != self.popupWebView || !self.popupNavigationController || ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled)) return;
    self.popupNavigationController.topViewController.title = @"Could not load — Retry or Done";
    NSLog(@"[Navigation] managed window load failed domain=%@ code=%ld", error.domain, (long)error.code);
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
