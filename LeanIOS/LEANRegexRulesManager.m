//
//  LEANRegexRulesManager.m
//  GonativeIO
//
//  Created by bld ai on 6/14/22.
//  Copyright © 2022 GoNative.io LLC. All rights reserved.
//

#import "LEANRegexRulesManager.h"
#import "LEANWindowsManager.h"
#import "GonativeIO-Swift.h"

@interface LEANRegexRulesManager()
@property LEANWindowsManager *windowsManager;
@property NSArray<NSDictionary *> *regexRules;
@end

@implementation LEANRegexRulesManager

- (instancetype)initWithWvc:(LEANWebViewController *)wvc
{
    self = [super init];
    if (self) {
        self.windowsManager = [[LEANWindowsManager alloc] initWithWvc:wvc];
        [self initializeValues];
    }
    return self;
}

- (void)initializeValues {
    NSArray<NSDictionary *> *regexRules;
    [[GoNativeAppConfig sharedAppConfig] initializeRegexRules:&regexRules];
    self.regexRules = regexRules;
}

- (void)handleUrl:(NSURL *)url query:(NSDictionary*)query {
    if ([@"/set" isEqualToString:url.path]) {
        [self setRules:query[@"rules"]];
    }
}

- (void)setRules:(NSArray *)rules {
    NSArray *regexRules;
    [[GoNativeAppConfig sharedAppConfig] setNewRegexRules:rules regexRulesArray:&regexRules];
    self.regexRules = regexRules;
}

- (BOOL)shouldHandleRequest:(NSURLRequest *)request {
    return [self shouldHandleRequest:request isUserInitiated:NO];
}

- (BOOL)shouldHandleRequest:(NSURLRequest *)request isUserInitiated:(BOOL)isUserInitiated {
    NSURL *url = [request URL];
    NSString *urlString = [url absoluteString];

    // Only rules the app owner explicitly configured may divert, block or hand
    // a request to the system browser. There is deliberately no
    // "anything that is not the initial host goes to Safari" fallback, and no
    // shipped rule blocks external destinations: appConfig.json ships
    // navigation.regexInternalExternal inactive with an empty rule list, so
    // ordinary navigation to other HTTP/HTTPS domains loads in the shell like
    // any normal website navigation.
    NSDictionary *matchResult = [[GoNativeAppConfig sharedAppConfig] getRegexRuleForURL:urlString rules:self.regexRules];

    BOOL matchedRegex = [matchResult[@"matches"] boolValue];
    if (matchedRegex) {
        NSString *mode = matchResult[@"mode"];

        if ([mode isKindOfClass:[NSString class]] && ![mode isEqualToString:@"internal"]) {
            [self.windowsManager openUrl:request.URL mode:mode isUserInitiated:isUserInitiated];
            return NO;
        }
    }

    return YES;
}

@end
