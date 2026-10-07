//
//  LEANPerf.m
//  Ani
//

#import "LEANPerf.h"
#import <os/signpost.h>

static os_log_t perfLog;
static os_signpost_id_t launchIntervalID;
static CFAbsoluteTime launchStart = 0;
static BOOL launchEnded = NO;

@implementation LEANPerf

+ (void)initialize
{
    if (self == [LEANPerf class]) {
        perfLog = os_log_create("com.ani.pm.ios", "PERF");
    }
}

+ (void)markLaunchStart
{
    if (launchStart != 0) return;
    launchStart = CFAbsoluteTimeGetCurrent();
    launchIntervalID = os_signpost_id_generate(perfLog);
    os_signpost_interval_begin(perfLog, launchIntervalID, "AppLaunch");
    NSLog(@"[Perf] launch clock started");
}

+ (void)milestone:(NSString *)name
{
    if (launchStart == 0) return;
    double ms = (CFAbsoluteTimeGetCurrent() - launchStart) * 1000.0;
    NSLog(@"[Perf] milestone %@: +%.0f ms", name, ms);
    os_signpost_id_t spid = os_signpost_id_generate(perfLog);
    os_signpost_event_emit(perfLog, spid, "%{public}s (+%.0fms)", name.UTF8String ?: "", ms);
}

+ (void)markLaunchEnd
{
    if (launchStart == 0 || launchEnded) return;
    launchEnded = YES;
    double ms = (CFAbsoluteTimeGetCurrent() - launchStart) * 1000.0;
    NSLog(@"[Perf] first page shown: +%.0f ms", ms);
    os_signpost_interval_end(perfLog, launchIntervalID, "AppLaunch", "%{public}.0fms", ms);
}

@end
