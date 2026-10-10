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
/// One bounded, explicitly approved window. Uses WebKit's supplied configuration
/// (cookies/process pool/preferences) but never installs the app's native bridge.
- (WKWebView *)createApprovedPopupWithConfiguration:(WKWebViewConfiguration *)configuration
                                           request:(NSURLRequest *)request
                                        loadRequest:(BOOL)loadRequest;
- (void)closePopup;
@end
