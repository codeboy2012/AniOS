//
//  LEANScreenTimeReporter.h
//  Ani
//
//  Screen Time diagnostics for Ani's WKWebView navigation.
//
//  WKWebView can participate in Screen Time usage attribution and restrictions.
//  Apple's documented APIs distinguish webpage usage reporting (STWebpageController),
//  Screen Time website App Limits (WKWebView.isBlockedByScreenTime on newer OSes),
//  and Content & Privacy web restrictions. An app cannot infer website-content
//  restrictions from undocumented WebKit error codes, nor promise how Settings
//  attributes WKWebView usage based solely on an STWebpageController property.
//  This reporter intentionally does not create an overlapping controller,
//  shield view, or claim that website use becomes app-only.
//

#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LEANScreenTimeReporter : NSObject

/// Singleton diagnostics helper. It does not modify attribution or restrictions.
@property (class, nonatomic, readonly) LEANScreenTimeReporter *sharedReporter;

/// Read-only platform classification. Never treats private numeric error codes
/// as documented Screen Time facts; returns no URL or browsing query data.
- (NSDictionary<NSString *, id> *)diagnosticsForWebView:(WKWebView *)webView error:(nullable NSError *)error;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
