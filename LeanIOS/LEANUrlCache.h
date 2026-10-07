//
//  LEANUrlCache.h
//  GoNativeIOS
//
//  Created by Weiyin He on 6/4/14.
//  Copyright (c) 2014 The Lean App. All rights reserved.
//

#import <Foundation/Foundation.h>

@interface LEANUrlCache : NSObject

// YES when the app bundle ships a localCache.zip (the only way the cache has
// entries). Cheap, computed once.
+ (BOOL)hasLocalCacheBundle;

@end
- (BOOL)hasCacheForRequest:(NSURLRequest*)request;
- (NSCachedURLResponse *)cachedResponseForRequest:(NSURLRequest *)request;
@end
