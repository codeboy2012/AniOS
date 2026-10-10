//
//  LEANWindowManager.h
//  MedianIOS
//
//  Created by bld on 2/9/24.
//  Copyright © 2024 GoNative.io LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "LEANWebViewController.h"

@interface LEANWindowsManager : NSObject
- (instancetype)initWithWvc:(LEANWebViewController *)wvc;
- (void)openUrl:(NSURL *)url mode:(NSString *)mode;
- (void)openUrl:(NSURL *)url mode:(NSString *)mode isUserInitiated:(BOOL)isUserInitiated;

/// Hosts the window WebKit asked for in
/// webView:createWebViewWithConfiguration:forNavigationAction:windowFeatures:.
/// Uses WebKit's supplied configuration (same process pool, website data store
/// and preferences) but never installs the app's native bridge into the
/// site-opened window. Returns nil when the request cannot be hosted.
- (WKWebView *)createPopupWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
                                           request:(NSURLRequest *)request
                                       loadRequest:(BOOL)loadRequest;
- (void)closePopup;
@end
