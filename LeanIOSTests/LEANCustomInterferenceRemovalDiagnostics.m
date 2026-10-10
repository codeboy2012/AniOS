//
//  LEANCustomInterferenceRemovalDiagnostics.m
//  AniTests
//
//  Regression guards for the shell being a *clean* website container.
//
//  The app previously shipped an ad/tracker/popup content blocker, a native
//  popup policy (LEANPopupGuard) and a "default deny" regex navigation policy
//  that blocked every destination outside ani.pm. All of that is app-specific
//  interference with ordinary website behavior, so it was removed. These tests
//  fail if any of it (or an equivalent) comes back — in shipped configuration,
//  in the compiled app, or in the JavaScript the shell injects into pages.
//
//  Checks are static/unit-level: no network, no page load.
//

#import <XCTest/XCTest.h>
#import <Foundation/Foundation.h>

static NSString * const kRemovalDiag = @"[RemovalDiag]";

@interface LEANCustomInterferenceRemovalDiagnostics : XCTestCase
- (void)collectBlockingRules:(id)node into:(NSMutableArray *)out;
@end

@implementation LEANCustomInterferenceRemovalDiagnostics

#pragma mark - helpers

- (NSDictionary *)bundledAppConfig
{
    NSURL *file = [[NSBundle mainBundle] URLForResource:@"appConfig" withExtension:@"json"];
    XCTAssertNotNil(file, @"appConfig.json must ship in the app bundle");
    NSData *data = [NSData dataWithContentsOfURL:file];
    XCTAssertNotNil(data);
    NSError *error = nil;
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
    XCTAssertNil(error, @"appConfig.json must be valid JSON: %@", error);
    XCTAssertTrue([json isKindOfClass:[NSDictionary class]], @"appConfig.json must be an object");
    return json;
}

- (NSString *)bundledStringResource:(NSString *)name extension:(NSString *)extension
{
    NSURL *file = [[NSBundle mainBundle] URLForResource:name withExtension:extension];
    if (!file) return nil;
    return [NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:NULL];
}

// Removes // line comments and /* */ block comments so an assertion can be
// made about *code* rather than about documentation that mentions the same
// identifiers (the bundled custom JS carries an explanatory comment).
- (NSString *)javascriptCodeOnly:(NSString *)source
{
    if (!source) return nil;
    NSMutableString *out = [NSMutableString string];
    NSUInteger length = source.length;
    NSUInteger i = 0;
    while (i < length) {
        unichar c = [source characterAtIndex:i];
        if (c == '/' && i + 1 < length) {
            unichar next = [source characterAtIndex:i + 1];
            if (next == '/') {
                while (i < length && [source characterAtIndex:i] != '\n') i++;
                continue;
            }
            if (next == '*') {
                i += 2;
                while (i + 1 < length &&
                       !([source characterAtIndex:i] == '*' && [source characterAtIndex:i + 1] == '/')) i++;
                i = MIN(length, i + 2);
                continue;
            }
        }
        [out appendFormat:@"%C", c];
        i++;
    }
    return out;
}

#pragma mark - the removed implementations are really gone

- (void)test_40_customBlockerAndPopupPolicyClassesAreNotInTheApp
{
    XCTAssertNil(NSClassFromString(@"LEANPopupGuard"),
        @"LEANPopupGuard (native popup suppression policy) must not ship");
    XCTAssertNil(NSClassFromString(@"LEANContentBlocker"),
        @"LEANContentBlocker (native ad/tracker/popup rule lists) must not ship");
    NSLog(@"%@ popup policy + content blocker classes absent from the app", kRemovalDiag);
}

- (void)test_41_noContentRuleResourcesAreBundled
{
    for (NSString *category in @[@"ads", @"trackers", @"popups"]) {
        NSString *name = [NSString stringWithFormat:@"blocker-%@", category];
        XCTAssertNil([[NSBundle mainBundle] URLForResource:name withExtension:@"json"],
            @"blocker-%@.json must not be bundled: domain block lists are not the shell's job", category);
    }
    NSLog(@"%@ no blocker-{ads,trackers,popups}.json rule resources in the app bundle", kRemovalDiag);
}

#pragma mark - shipped configuration contains no restrictive URL policy

- (void)test_42_appConfigShipsNoDenyListOrRestrictiveUrlRules
{
    NSDictionary *config = [self bundledAppConfig];
    NSDictionary *navigation = config[@"navigation"];
    XCTAssertTrue([navigation isKindOfClass:[NSDictionary class]]);

    NSDictionary *rules = navigation[@"regexInternalExternal"];
    XCTAssertTrue([rules isKindOfClass:[NSDictionary class]],
        @"navigation.regexInternalExternal must be present so its (inactive) state is explicit");
    XCTAssertEqualObjects(rules[@"active"], @NO,
        @"navigation.regexInternalExternal must ship inactive: no rule may block or divert ordinary URLs");
    XCTAssertEqual([(NSArray *)rules[@"rules"] count], 0,
        @"navigation.regexInternalExternal must ship an empty rule list");

    // No rule anywhere in the configuration may be a blocking rule.
    NSMutableArray *blockingRules = [NSMutableArray array];
    [self collectBlockingRules:config into:blockingRules];
    XCTAssertEqual(blockingRules.count, 0,
        @"configuration must not contain blocking URL rules: %@", blockingRules);

    // The initial URL is still the site, and redirect/replace tables are empty.
    XCTAssertEqualObjects(config[@"general"][@"initialUrl"], @"https://ani.pm");
    XCTAssertEqual([(NSArray *)config[@"general"][@"replaceStrings"] count], 0);
    XCTAssertEqual([(NSArray *)navigation[@"redirects"] count], 0);
    XCTAssertEqual([(NSArray *)config[@"general"][@"nativeBridgeUrls"] count], 0,
        @"the native bridge must not be scoped to a hand-maintained URL allowlist");
    NSLog(@"%@ shipped config: initialUrl=%@ enableWindowOpen=%@ regexInternalExternal=%@",
          kRemovalDiag, config[@"general"][@"initialUrl"], config[@"general"][@"enableWindowOpen"], rules);
}

- (void)collectBlockingRules:(id)node into:(NSMutableArray *)out
{
    if ([node isKindOfClass:[NSArray class]]) {
        for (id child in (NSArray *)node) [self collectBlockingRules:child into:out];
        return;
    }
    if (![node isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *dict = (NSDictionary *)node;
    id mode = dict[@"mode"];
    if ([mode isKindOfClass:[NSString class]] && [mode isEqualToString:@"blocked"]) {
        [out addObject:dict];
    }
    for (id child in dict.allValues) [self collectBlockingRules:child into:out];
}

- (void)test_43_appConfigOpensRealWindowsAndShipsNoRemoteScript
{
    NSDictionary *config = [self bundledAppConfig];
    NSDictionary *general = config[@"general"];

    XCTAssertEqualObjects(general[@"enableWindowOpen"], @YES,
        @"enableWindowOpen must be YES so target=_blank / window.open reach WebKit's new-window delegate");

    XCTAssertNil(config[@"script"][@"customJSUrl"],
        @"the app must not fetch and inject a remote custom JavaScript file");

    XCTAssertEqualObjects(general[@"injectMedianJS"], @YES,
        @"the app's own documented bridge library stays available to the site");

    // Styling: the system status area is a real surface, not a transparent
    // strip that lets page content slide under the camera cutout.
    NSDictionary *styling = config[@"styling"];
    XCTAssertEqualObjects(styling[@"iosEnableOverlayInStatusBar"], @NO,
        @"content must not be placed under the status bar / camera cutout by default");
    XCTAssertEqualObjects(styling[@"iosTransparentNavBar"], @NO,
        @"the shell must not request a transparent navigation bar by default");
    NSLog(@"%@ no remote custom JS; opens real windows; content clear of the system top area", kRemovalDiag);
}

#pragma mark - injected JavaScript contains no page-modifying behavior

- (void)test_44_injectedCustomJavaScriptHasNoExecutableStatements
{
    for (NSString *name in @[@"customJS", @"iosCustomJS"]) {
        NSString *source = [self bundledStringResource:name extension:@"js"];
        XCTAssertNotNil(source, @"%@.js should resolve from the bundle", name);
        NSString *code = [self javascriptCodeOnly:source];
        NSString *trimmed = [code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        XCTAssertEqual(trimmed.length, 0u,
            @"%@.js must contain no executable statements; it is documentation only. Found: %@",
            name, trimmed);
    }
    NSLog(@"%@ injected custom JS (customJS/iosCustomJS) contains no code", kRemovalDiag);
}

- (void)test_45_injectedScriptsNeverTakeOverPageNavigation
{
    NSArray<NSString *> *forbidden = @[
        @"window.open",
        @"window['open']",
        @"window[\"open\"]",
        @"defineProperty(window",
        @"elementFromPoint",
        @"preventDefault",
        @".remove()",
        @"querySelectorAll",
    ];

    // Comments are stripped first: the bundled custom JS documents *why* it no
    // longer replaces window.open, and a documentation line is not code. The
    // assertion is about executable statements only.
    NSArray<NSString *> *scripts = @[
        [self javascriptCodeOnly:[self bundledStringResource:@"customJS" extension:@"js"] ?: @""],
        [self javascriptCodeOnly:[self bundledStringResource:@"iosCustomJS" extension:@"js"] ?: @""],
        [self javascriptCodeOnly:[self bundledStringResource:@"GoNativeJSBridgeLibrary" extension:@"js"] ?: @""],
    ];

    for (NSString *source in scripts) {
        for (NSString *pattern in forbidden) {
            XCTAssertEqual([source rangeOfString:pattern].location, NSNotFound,
                @"bundled script must not contain '%@' — the shell must not replace window.open, "
                @"cancel page clicks, or delete page elements", pattern);
        }
    }
    NSLog(@"%@ no injected script takes over window.open, clicks or element removal", kRemovalDiag);
}

- (void)test_46_injectedStylesheetsAddNoHidingRules
{
    for (NSString *name in @[@"customCSS", @"iosCustomCSS"]) {
        NSString *source = [self bundledStringResource:name extension:@"css"];
        XCTAssertNotNil(source, @"%@.css should resolve from the bundle", name);
        XCTAssertEqual([source rangeOfString:@"{"].location, NSNotFound,
            @"%@.css must define no rules; injected CSS may not hide or restyle page content", name);
        XCTAssertEqual([source rangeOfString:@"display"].location, NSNotFound);
        XCTAssertEqual([source rangeOfString:@"visibility"].location, NSNotFound);
    }
    NSLog(@"%@ injected stylesheets (customCSS/iosCustomCSS) define no rules", kRemovalDiag);
}

@end
