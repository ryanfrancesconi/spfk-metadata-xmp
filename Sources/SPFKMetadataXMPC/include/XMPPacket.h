// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

#pragma once

#import <Foundation/Foundation.h>

#import "XMPFile.h"

NS_ASSUME_NONNULL_BEGIN

/// Packet operations that touch no file: XMPCore alone, no format handler.
@interface XMPPacket : NSObject

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// `XMPFile.getProperties:fromPath:error:` over a packet string.
+ (nullable NSArray<NSArray<NSString *> *> *)getProperties:(nonnull NSArray<XMPPropertyReadEntry *> *)properties
                                                  inPacket:(nonnull NSString *)packet
                                                     error:(NSError * _Nullable * _Nullable)error;

/// The top-level properties that differ between the packets, each as `[namespace, path]`.
+ (nullable NSArray<NSArray<NSString *> *> *)changedPropertiesFromBaseline:(nullable NSString *)baseline
                                                                    edited:(nonnull NSString *)edited
                                                                     error:(NSError * _Nullable * _Nullable)error;

/// Applies the properties that differ between `baseline` and `edited` onto `current`, serialized
/// with the packet wrapper and padding. An empty string when the result holds no properties.
+ (nullable NSString *)mergeChangesFromBaseline:(nullable NSString *)baseline
                                         edited:(nonnull NSString *)edited
                                           onto:(nullable NSString *)current
                                          error:(NSError * _Nullable * _Nullable)error;

/// `packet` with each of `keys`, as `[namespace, path]`, replaced by `source`'s or removed where
/// `source` lacks it. An empty string when the result holds no properties.
+ (nullable NSString *)replaceProperties:(nonnull NSArray<NSArray<NSString *> *> *)keys
                              fromPacket:(nullable NSString *)source
                                inPacket:(nonnull NSString *)packet
                                   error:(NSError * _Nullable * _Nullable)error;

/// Applies the writes to `packet` (nil or empty for a new one), serialized as `mergeChangesFromBaseline`
/// serializes. Properties not written are kept. An empty string when the result holds no properties.
+ (nullable NSString *)applyProperties:(nonnull NSArray<XMPPropertyWriteEntry *> *)properties
                              toPacket:(nullable NSString *)packet
                                 error:(NSError * _Nullable * _Nullable)error;

/// A JPEG's standard packet with its extended packet merged back in. An empty string when the
/// result holds no properties.
+ (nullable NSString *)mergeJPEGStandard:(nonnull NSString *)standard
                               extension:(nonnull NSString *)extension
                                   error:(NSError * _Nullable * _Nullable)error;

/// `packet` split for a JPEG: `[standard, extended, digest]`, the last two empty when the packet
/// fits one segment.
+ (nullable NSArray<NSString *> *)packageForJPEG:(nonnull NSString *)packet
                                           error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
