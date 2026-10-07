//
//  LEANScreenTimeReporter.m
//  Ani
//
//  See LEANScreenTimeReporter.h for the full design rationale.
//
//  Implementation notes:
//  * The ScreenTime framework is deliberately NOT linked. The class is resolved
//    at runtime with NSClassFromString and invoked through the ObjC runtime.
//    This keeps a zero link-time footprint: on iOS 15.5–25 devices (no
//    ScreenTime framework) nothing is loaded and every call is a no-op; on
//    iOS 26+ the framework is already present in the process (WebKit links it)
//    so the class resolves without the app linking the framework itself.
//  * STWebpageController is declared here as a minimal ObjC interface matching
//    Apple's published interface (iOS 14+, public; see Apple's SDK sdkdb and
//    developer.apple.com/documentation/screentime/stwebpagecontroller).
//

#import "LEANScreenTimeReporter.h"
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

// Minimal mirror of Apple's public STWebpageController interface.
// Do not import <ScreenTime/STWebpageController.h>: importing it would
// auto-link the ScreenTime framework and create a hard LC_LOAD_DYLIB that
// crashes launch on iOS versions where the framework does not exist.
@interface STWebpageController : UIViewController
@property (nonatomic, copy, nullable) NSURL *URL;
@property (nonatomic, assign) BOOL suppressUsageRecording;
@property (nonatomic, assign) BOOL URLIsPlayingVideo;
@property (nonatomic, readonly) BOOL URLIsBlocked;
@end

NSNotificationName const LEANScreenTimeReporterDidChange = @"LEANScreenTimeReporterDidChange";

static NSString * const kDefaultsKeyAttributionAdoption = @"LEANScreenTimeAttributionAdoptionEnabled";

@implementation LEANScreenTimeReporter
{
    STWebpageController *_webpageController;
    __weak UIView *_attachedView;
    NSArray<NSLayoutConstraint *> *_shieldConstraints;
}

// Both accessors are implemented manually, so the backing ivar must be
// synthesized explicitly.
@synthesize attributionAdoptionEnabled = _attributionAdoptionEnabled;

#pragma mark - Class plumbing

+ (LEANScreenTimeReporter *)sharedReporter
{
    static LEANScreenTimeReporter *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[LEANScreenTimeReporter alloc] _init];
    });
    return shared;
}

- (instancetype)_init
{
    self = [super init];
    if (self) {
        // Default: adopt the documented suppression API (privacy-friendly).
        id stored = [NSUserDefaults.standardUserDefaults objectForKey:kDefaultsKeyAttributionAdoption];
        _attributionAdoptionEnabled = (stored == nil) ? YES : [stored boolValue];

        // Re-assert suppression after activation cycles (e.g. the shell's own
        // activation reconciliation) so no recording window can open.
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(applicationDidBecomeActive)
                                                     name:UIApplicationDidBecomeActiveNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self detach];
}

#pragma mark - Public API

- (BOOL)isManagingWebpageController
{
    return _webpageController != nil;
}

- (BOOL)usageRecordingSuppressed
{
    if (!_webpageController) {
        return NO;
    }
    return _webpageController.suppressUsageRecording;
}

- (NSURL *)reportedURL
{
    return _webpageController.URL;
}

- (BOOL)isAttributionAdoptionEnabled
{
    return _attributionAdoptionEnabled;
}

- (void)setAttributionAdoptionEnabled:(BOOL)enabled
{
    if (_attributionAdoptionEnabled == enabled) {
        return;
    }
    _attributionAdoptionEnabled = enabled;
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:kDefaultsKeyAttributionAdoption];

    if (!enabled) {
        [self detach];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:LEANScreenTimeReporterDidChange object:self];
}

- (void)attachToWebView:(UIView *)webView
{
    if (!_attributionAdoptionEnabled || webView == nil) {
        return;
    }

    // Resolve the ScreenTime class at runtime. nil on OS builds without the
    // framework (pre-iOS 26 and all simulators) -> stay a no-op.
    Class controllerClass = NSClassFromString(@"STWebpageController");
    if (controllerClass == nil) {
        return;
    }

    if (_webpageController == nil) {
        _webpageController = [[controllerClass alloc] init];
        if (_webpageController == nil) {
            return;
        }
        // The supported lever: this app's web content must not be recorded as
        // *web* usage; the app itself is recorded as normal app usage by iOS.
        _webpageController.suppressUsageRecording = YES;
    }

    UIView *shieldView = _webpageController.view;
    if (shieldView.superview != webView) {
        [self _unpinShield];
        [shieldView removeFromSuperview];
        // Pin with Auto Layout (not frames): attach happens in viewDidLoad,
        // before layout, where a frame would end up 0x0.
        shieldView.translatesAutoresizingMaskIntoConstraints = NO;
        [webView addSubview:shieldView]; // on top of the web content, per Apple's docs
        _shieldConstraints = @[
            [NSLayoutConstraint constraintWithItem:shieldView attribute:NSLayoutAttributeTop relatedBy:NSLayoutRelationEqual toItem:webView attribute:NSLayoutAttributeTop multiplier:1 constant:0],
            [NSLayoutConstraint constraintWithItem:shieldView attribute:NSLayoutAttributeBottom relatedBy:NSLayoutRelationEqual toItem:webView attribute:NSLayoutAttributeBottom multiplier:1 constant:0],
            [NSLayoutConstraint constraintWithItem:shieldView attribute:NSLayoutAttributeLeft relatedBy:NSLayoutRelationEqual toItem:webView attribute:NSLayoutAttributeLeft multiplier:1 constant:0],
            [NSLayoutConstraint constraintWithItem:shieldView attribute:NSLayoutAttributeRight relatedBy:NSLayoutRelationEqual toItem:webView attribute:NSLayoutAttributeRight multiplier:1 constant:0]
        ];
        [NSLayoutConstraint activateConstraints:_shieldConstraints];
        _attachedView = webView;
    }

    // Touch hard requirement: this overlay exists only for the attribution
    // declaration. It must never intercept touches or accessibility focus,
    // regardless of what the system shield draws.
    shieldView.userInteractionEnabled = NO;
    shieldView.isAccessibilityElement = NO;
    shieldView.accessibilityElementsHidden = YES;

    [self _notifyChanged];
}

- (void)_unpinShield
{
    if (_shieldConstraints.count > 0) {
        [NSLayoutConstraint deactivateConstraints:_shieldConstraints];
        _shieldConstraints = nil;
    }
    _attachedView = nil;
}

- (void)updateURL:(NSURL *)url
{
    if (!_webpageController) {
        return;
    }
    if (![_webpageController.URL isEqual:url]) {
        _webpageController.URL = url;
    }
}

- (void)mediaPlaybackDidStart
{
    if (_webpageController) {
        _webpageController.URLIsPlayingVideo = YES;
    }
}

- (void)mediaPlaybackDidStop
{
    if (_webpageController) {
        _webpageController.URLIsPlayingVideo = NO;
    }
}

- (void)applicationDidBecomeActive
{
    if (_webpageController) {
        // Idempotent re-assertion; cheap and keeps suppression airtight.
        _webpageController.suppressUsageRecording = YES;
    }
}

- (void)detach
{
    if (_webpageController) {
        [self _unpinShield];
        [_webpageController.view removeFromSuperview];
        _webpageController = nil;
        [self _notifyChanged];
    }
}

#pragma mark - Internals

- (void)_notifyChanged
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:LEANScreenTimeReporterDidChange object:self];
    });
}

@end
