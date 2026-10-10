//
//  LEANScreenTimeReporter.m
//  Ani
//
//  Diagnostics only: this class observes public WebKit state and does not
//  alter Screen Time attribution, website restrictions, or browsing behavior.
//

#import "LEANScreenTimeReporter.h"
#import <WebKit/WebKit.h>

@interface LEANScreenTimeReporter ()
- (instancetype)initPrivate;
@end

@implementation LEANScreenTimeReporter

- (instancetype)initPrivate
{
    return [super init];
}

+ (LEANScreenTimeReporter *)sharedReporter
{
    static LEANScreenTimeReporter *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[LEANScreenTimeReporter alloc] initPrivate];
    });
    return shared;
}

- (NSDictionary<NSString *, id> *)diagnosticsForWebView:(WKWebView *)webView error:(NSError *)error
{
    if (!webView) return @{
        @"classification": error ? @"navigation-error-unclassified" : @"webview-unavailable",
        @"appLimitStatusAvailable": @NO,
        @"websiteAppLimitBlocked": @NO,
        @"usageAttribution": @"not-observable-via-this-api",
        @"contentRestrictions": @"not-inferred-from-app-limit-status",
        @"persistentWebsiteDataStore": @NO,
        @"errorDomain": error.domain ?: @"none",
        @"errorCode": @(error ? error.code : 0)
    };

    if (!webView.configuration) return @{
        @"classification": error ? @"navigation-error-unclassified" : @"webview-unavailable",
        @"appLimitStatusAvailable": @NO,
        @"websiteAppLimitBlocked": @NO,
        @"usageAttribution": @"not-observable-via-this-api",
        @"contentRestrictions": @"not-inferred-from-app-limit-status",
        @"persistentWebsiteDataStore": @NO,
        @"errorDomain": error.domain ?: @"none",
        @"errorCode": @(error ? error.code : 0)
    };

    BOOL appLimitStatusAvailable = NO;
    BOOL websiteAppLimitBlocked = NO;
    if (@available(iOS 26.0, *)) {
        appLimitStatusAvailable = YES;
        websiteAppLimitBlocked = webView.isBlockedByScreenTime;
    }

    NSString *classification = error ? @"navigation-error-unclassified"
        : (websiteAppLimitBlocked ? @"website-app-limit" : appLimitStatusAvailable ? @"no-app-limit-reported" : @"app-limit-status-unavailable");
    WKWebsiteDataStore *dataStore = webView.configuration.websiteDataStore;
    BOOL persistentStore = dataStore ? dataStore.isPersistent : NO;
    return @{
        @"classification": classification,
        @"appLimitStatusAvailable": @(appLimitStatusAvailable),
        @"websiteAppLimitBlocked": @(websiteAppLimitBlocked),
        @"usageAttribution": @"not-observable-via-this-api",
        @"contentRestrictions": @"not-inferred-from-app-limit-status",
        @"persistentWebsiteDataStore": @(persistentStore),
        @"errorDomain": error.domain ?: @"none",
        @"errorCode": @(error ? error.code : 0)
    };
}

@end
