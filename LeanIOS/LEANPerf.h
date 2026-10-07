//
//  LEANPerf.h
//  Ani
//
//  Instruments-compatible performance instrumentation. Emits os_signpost
//  intervals/events on the "PERF" log category (visible in Instruments'
//  os_signpost instrument) and matching "[Perf]" NSLog lines that the CI
//  test log captures, so launch behavior is measurable on every build.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LEANPerf : NSObject

// Call once at the very start of -application:didFinishLaunchingWithOptions:.
// Starts the "AppLaunch" signpost interval and the launch clock. Later calls
// are no-ops.
+ (void)markLaunchStart;

// Records a named launch milestone: "[Perf] milestone <name>: +N ms" plus an
// os_signpost event. No-op before markLaunchStart.
+ (void)milestone:(NSString *)name;

// Ends the "AppLaunch" signpost interval and logs the total. No-op if the
// launch interval never started or already ended.
+ (void)markLaunchEnd;

@end

NS_ASSUME_NONNULL_END
