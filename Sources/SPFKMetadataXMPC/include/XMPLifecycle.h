// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

#pragma once

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Wraps XMPLifecycle for Swift interop. API will be initialized automatically lazily, but
/// terminate should be called on application shutdown once.
@interface XMPLifecycle : NSObject

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// Initializes the toolkit once per process; later calls return at once. Not named `initialize`,
/// which would override NSObject's `+initialize` and run on the class's first message.
+ (bool)ensureInitialized;
+ (bool)isInitialized;
+ (void)terminate;

/// Registers a schema namespace for the rest of the process, returning the prefix in use for it.
/// Repeating the call returns the prefix already registered.
+ (nullable NSString *)registerNamespace:(nonnull NSString *)uri
                         suggestedPrefix:(nonnull NSString *)suggestedPrefix
                                   error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
