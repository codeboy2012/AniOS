//
//  LEANContentBlocker.m
//  Ani
//
//  See LEANContentBlocker.h for the design contract.
//
//  Rule compilation is asynchronous (WKContentRuleListStore) but the rule
//  sources are static bundle resources, so each category compiles at most
//  once per app run and is cached in compiledRules. applyToWebView: installs
//  whatever is currently both enabled and compiled; reapplyToAllWebViews
//  keeps live web views in sync when the user toggles a category.
//

#import "LEANContentBlocker.h"
#import <os/log.h>

NSString * const LEANBlockerSettingsChangedNotification = @"LEANContentBlockerSettingsChanged";

static NSString * const kDefaultsKeyAds = @"leanContentBlocker.adsEnabled";
static NSString * const kDefaultsKeyTrackers = @"leanContentBlocker.trackersEnabled";
static NSString * const kDefaultsKeyPopups = @"leanContentBlocker.popupsEnabled";

// Static allowlist: first-party and playback-critical host suffixes that
// content rules must never interfere with. The bundled rules are additionally
// domain-targeted away from these hosts; this is defense in depth for the
// player and first-party surfaces. ani.pm's analytics beacon
// (static.cloudflareinsights.com) is deliberately NOT allowlisted — it is a
// cross-site tracker and is covered by the trackers category.
static NSArray<NSString *> *LEANBlockerAllowlistedHostSuffixes(void)
{
    static NSArray<NSString *> *hosts;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        hosts = @[
            @"ani.pm",      // first party: API, auth, media, metadata
            @"settlar.io",  // player integration used by ani.pm embeds
        ];
    });
    return hosts;
}

static os_log_t LEANBlockerLog(void)
{
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ log = os_log_create("com.ani.pm.ios", "BLOCKER"); });
    return log;
}

@interface LEANContentBlocker ()
@property (strong, nonatomic) NSHashTable<WKWebView *> *knownWebViews;
@property (strong, nonatomic) NSMutableDictionary<NSString *, WKContentRuleList *> *compiledRules;
@end

@implementation LEANContentBlocker

+ (LEANContentBlocker *)shared
{
    static LEANContentBlocker *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[LEANContentBlocker alloc] init];
    });
    return shared;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        // Weak table: a closed web view must not be kept alive by the blocker.
        self.knownWebViews = [NSHashTable weakObjectsHashTable];
        self.compiledRules = [NSMutableDictionary dictionary];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(settingsChanged)
                                                     name:LEANBlockerSettingsChangedNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Settings (persisted; default ON = privacy-friendly)

- (BOOL)adsEnabled      { id v = [NSUserDefaults.standardUserDefaults objectForKey:kDefaultsKeyAds];      return v == nil ? YES : [v boolValue]; }
- (BOOL)trackersEnabled { id v = [NSUserDefaults.standardUserDefaults objectForKey:kDefaultsKeyTrackers]; return v == nil ? YES : [v boolValue]; }
- (BOOL)popupsEnabled   { id v = [NSUserDefaults.standardUserDefaults objectForKey:kDefaultsKeyPopups];   return v == nil ? YES : [v boolValue]; }

- (void)setAdsEnabled:(BOOL)enabled      { [NSUserDefaults.standardUserDefaults setBool:enabled forKey:kDefaultsKeyAds];      [self notifySettingsChanged]; }
- (void)setTrackersEnabled:(BOOL)enabled { [NSUserDefaults.standardUserDefaults setBool:enabled forKey:kDefaultsKeyTrackers]; [self notifySettingsChanged]; }
- (void)setPopupsEnabled:(BOOL)enabled   { [NSUserDefaults.standardUserDefaults setBool:enabled forKey:kDefaultsKeyPopups];   [self notifySettingsChanged]; }

- (void)notifySettingsChanged
{
    [[NSNotificationCenter defaultCenter] postNotificationName:LEANBlockerSettingsChangedNotification object:nil];
}

- (void)settingsChanged
{
    [self reapplyToAllWebViews];
}

#pragma mark - Rule compilation

+ (NSString *)storeIdentifierForCategory:(NSString *)category
{
    return [NSString stringWithFormat:@"lean-blocker-%@", category];
}

+ (NSString *)resourceNameForCategory:(NSString *)category
{
    return [NSString stringWithFormat:@"blocker-%@", category];
}

// Compiles every enabled-but-uncompiled category, then calls done() on the
// main queue exactly once. done() may be nil.
- (void)ensureRulesForEnabledCategories:(void (^)(void))done
{
    NSMutableArray<NSString *> *needed = [NSMutableArray array];
    if ([self adsEnabled]      && !self.compiledRules[@"ads"])      [needed addObject:@"ads"];
    if ([self trackersEnabled] && !self.compiledRules[@"trackers"]) [needed addObject:@"trackers"];
    if ([self popupsEnabled]   && !self.compiledRules[@"popups"])   [needed addObject:@"popups"];

    if (needed.count == 0) {
        if (done) done();
        return;
    }

    // Guard against re-entrancy while a compile is in flight: mark the
    // category with a nil placeholder so subsequent calls skip it; the
    // completion replaces the placeholder or removes it on failure.
    for (NSString *category in needed) {
        self.compiledRules[category] = nil; // reserved
    }

    __block NSInteger remaining = needed.count;
    void (^oneDone)(NSString *, WKContentRuleList *) = ^(NSString *category, WKContentRuleList *ruleList) {
        if (ruleList) {
            self.compiledRules[category] = ruleList;
        } else {
            [self.compiledRules removeObjectForKey:category];
        }
        remaining--;
        if (remaining == 0 && done) done();
    };

    for (NSString *category in needed) {
        NSURL *file = [[NSBundle mainBundle] URLForResource:[LEANContentBlocker resourceNameForCategory:category]
                                              withExtension:@"json"];
        if (!file) {
            os_log_error(LEANBlockerLog(), "missing rule resource for category %{public}@", category);
            oneDone(category, nil);
            continue;
        }
        NSError *readError = nil;
        NSString *json = [NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:&readError];
        if (!json) {
            os_log_error(LEANBlockerLog(), "unreadable rules for %{public}@: %{public}@", category, readError);
            oneDone(category, nil);
            continue;
        }
        WKContentRuleListStore *store = [WKContentRuleListStore defaultStore];
        NSString *identifier = [LEANContentBlocker storeIdentifierForCategory:category];
        [store compileContentRuleListForIdentifier:identifier
                             encodedContentRuleList:json
                                  completionHandler:^(WKContentRuleList *ruleList, NSError *error) {
            if (error || !ruleList) {
                os_log_error(LEANBlockerLog(), "compile failed for %{public}@: %{public}@", category, error);
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                oneDone(category, error ? nil : ruleList);
            });
        }];
    }
}

#pragma mark - Installation

- (NSArray<NSString *> *)desiredCategories
{
    NSMutableArray *out = [NSMutableArray array];
    if ([self adsEnabled]      && self.compiledRules[@"ads"])      [out addObject:@"ads"];
    if ([self trackersEnabled] && self.compiledRules[@"trackers"]) [out addObject:@"trackers"];
    if ([self popupsEnabled]   && self.compiledRules[@"popups"])   [out addObject:@"popups"];
    return out;
}

- (void)applyToWebView:(WKWebView *)webView
{
    if (!webView) return;
    [self.knownWebViews addObject:webView];

    [self ensureRulesForEnabledCategories:^{
        [self installDesiredRulesOnWebView:webView];
    }];
}

- (void)reapplyToAllWebViews
{
    // Drop deallocated web views from the weak table first.
    NSMutableArray<WKWebView *> *dead = [NSMutableArray array];
    for (WKWebView *wv in self.knownWebViews) if (!wv) [dead addObject:wv];
    for (WKWebView *wv in dead) [self.knownWebViews removeObject:wv];

    [self ensureRulesForEnabledCategories:^{
        for (WKWebView *webView in [self.knownWebViews copy]) {
            [self installDesiredRulesOnWebView:webView];
        }
    }];
}

- (void)installDesiredRulesOnWebView:(WKWebView *)webView
{
    if (!webView) return;
    WKUserContentController *ucc = webView.configuration.userContentController;
    if (!ucc) return;

    NSMutableSet<NSString *> *desired = [NSMutableSet setWithArray:[self desiredCategories]];

    for (NSString *category in @[@"ads", @"trackers", @"popups"]) {
        NSString *identifier = [LEANContentBlocker storeIdentifierForCategory:category];
        BOOL isInstalled = NO;
        for (WKContentRuleList *installed in ucc.contentRuleLists) {
            if ([installed.identifier isEqualToString:identifier]) { isInstalled = YES; break; }
        }
        if (isInstalled && ![desired containsObject:category]) {
            [ucc removeContentRuleListForIdentifier:identifier];
        }
        else if (!isInstalled && [desired containsObject:category]) {
            [ucc addContentRuleList:self.compiledRules[category]];
        }
    }
}

#pragma mark - Allowlist

+ (BOOL)isAllowlistedPlaybackOrFirstPartyURL:(NSURL *)url
{
    if (!url.host) return NO;
    for (NSString *suffix in LEANBlockerAllowlistedHostSuffixes()) {
        if ([url.host isEqualToString:suffix] ||
            [url.host hasSuffix:[NSString stringWithFormat:@".%@", suffix]]) {
            return YES;
        }
    }
    return NO;
}

@end
