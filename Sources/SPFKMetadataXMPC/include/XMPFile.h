// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

#pragma once

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// One property to write in a batch `setProperties:toPath:` call.
/// Mirrors the C++ `XMPPropertyWrite` struct on the ObjC++ side of the bridge.
@interface XMPPropertyWriteEntry : NSObject

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@property (nonatomic, strong, readonly) NSString *ns;
@property (nonatomic, strong, readonly) NSString *propName;
@property (nonatomic, strong, readonly) NSArray<NSString *> *values;
@property (nonatomic, readonly) bool isArray;
@property (nonatomic, readonly) bool isOrdered;

/// Writes the array in the form the property already has, an `rdf:Bag` when absent, in place of
/// `isOrdered`. The write fails when the property exists in another form, `rdf:Alt` included.
@property (nonatomic, readonly) bool keepsExistingForm;
@property (nonatomic, readonly) bool isLocalized;

@property (nonatomic, readonly) bool isRemoval;

/// When set, `propName` is a field of this struct, in the same namespace.
@property (nonatomic, strong, readonly, nullable) NSString *structName;

/// `isArray: false` uses `values.firstObject` as a single simple value.
/// `isArray: true` replaces the whole array with `values`, in order: an `rdf:Seq` when
/// `isOrdered`, an `rdf:Bag` otherwise.
- (nonnull instancetype)initWithNamespace:(nonnull NSString *)ns
                                  propName:(nonnull NSString *)propName
                                    values:(nonnull NSArray<NSString *> *)values
                                   isArray:(bool)isArray
                                 isOrdered:(bool)isOrdered;

/// Replaces the whole array with `values`, keeping the form the property already has; see
/// `keepsExistingForm`.
- (nonnull instancetype)initWithNamespace:(nonnull NSString *)ns
                                  propName:(nonnull NSString *)propName
                   valuesKeepingArrayForm:(nonnull NSArray<NSString *> *)values;

/// Writes `value` as the `x-default` entry of an `rdf:Alt` language alternative, keeping the
/// other languages' entries.
- (nonnull instancetype)initWithNamespace:(nonnull NSString *)ns
                                  propName:(nonnull NSString *)propName
                            localizedValue:(nonnull NSString *)value;

/// Removes the property entirely rather than writing a value.
///
/// An empty value is not a removal: writing `""` stores a literal empty value. This deletes the
/// whole subtree, so a language alternative clears in every language rather than leaving
/// entries the user cannot see or edit.
- (nonnull instancetype)initWithRemovalOfNamespace:(nonnull NSString *)ns
                                           propName:(nonnull NSString *)propName;

/// Sets one text field of a struct, creating the struct if needed, or removes the field when
/// `value` is nil. Removing the last field removes the struct.
- (nonnull instancetype)initWithNamespace:(nonnull NSString *)ns
                                structName:(nonnull NSString *)structName
                                 fieldName:(nonnull NSString *)fieldName
                                     value:(nullable NSString *)value;

@end

/// One property to read in a batch `getProperties:fromPath:error:` call.
@interface XMPPropertyReadEntry : NSObject

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@property (nonatomic, strong, readonly) NSString *ns;
@property (nonatomic, strong, readonly) NSString *propName;
@property (nonatomic, readonly) bool isArray;

/// When set, `propName` is a field of this struct, in the same namespace.
@property (nonatomic, strong, readonly, nullable) NSString *structName;

- (nonnull instancetype)initWithNamespace:(nonnull NSString *)ns
                                  propName:(nonnull NSString *)propName
                                   isArray:(bool)isArray;

/// Reads one text field of a struct.
- (nonnull instancetype)initWithNamespace:(nonnull NSString *)ns
                                structName:(nonnull NSString *)structName
                                 fieldName:(nonnull NSString *)fieldName;

@end

/// `NSError` codes in the `XMPFile` domain.
typedef NS_ENUM(NSInteger, XMPFileErrorCode) {
    /// The file could not be opened or the toolkit failed reading it.
    XMPFileErrorCodeFailed = 1,
    /// The file was read and holds no XMP.
    XMPFileErrorCodeNoPacket = 2,
};

@interface XMPFile : NSObject

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// The file's XMP packet as an XML string, or nil with an error whose code is
/// `XMPFileErrorCodeNoPacket` when it has none and `XMPFileErrorCodeFailed` when it can't be read.
+ (nullable NSString *)xmpStringAtPath:(nonnull NSString *)path
                                 error:(NSError * _Nullable * _Nullable)error;

/// Replaces the file's XMP packet with `xmlString`. On WAV, AIFF, MP3 and TIFF the toolkit also
/// rewrites the native metadata the packet mirrors.
+ (BOOL)write:(nonnull NSString *)xmlString
       toPath:(nonnull NSString *)toPath
        error:(NSError * _Nullable * _Nullable)error;

/// Applies the top-level properties that differ between `baseline` and `edited` to the file's
/// current packet, leaving the rest as the file has them. `baseline` nil means the file had none.
+ (BOOL)applyChangesFromBaseline:(nullable NSString *)baseline
                          edited:(nonnull NSString *)edited
                          toPath:(nonnull NSString *)toPath
                           error:(NSError * _Nullable * _Nullable)error;

/// Removes the file's XMP-only properties, keeping those the MPEG-4 handler mirrors from native
/// metadata. Refused, leaving the file untouched, for any format but the MPEG-4 family.
+ (BOOL)removeFromPath:(nonnull NSString *)path
                 error:(NSError * _Nullable * _Nullable)error;

/// Set a single simple-value XMP property, preserving all other existing content
/// (load-then-mutate-then-put, unlike write:toPath: which overwrites the whole packet).
+ (BOOL)setProperty:(nonnull NSString *)ns
            propName:(nonnull NSString *)propName
               value:(nonnull NSString *)value
              toPath:(nonnull NSString *)toPath
               error:(NSError * _Nullable * _Nullable)error;

/// Replace a whole array-value XMP property (e.g. dc:subject) with `values`, preserving
/// all other existing content. `isOrdered` selects rdf:Seq (true) vs rdf:Bag (false, the
/// default for most XMP arrays including dc:subject).
+ (BOOL)setArrayProperty:(nonnull NSString *)ns
                 propName:(nonnull NSString *)propName
                   values:(nonnull NSArray<NSString *> *)values
                isOrdered:(bool)isOrdered
                   toPath:(nonnull NSString *)toPath
                    error:(NSError * _Nullable * _Nullable)error;

/// Write multiple properties (simple, array, and/or removals) in a single open/read/[mutations]/
/// write/close cycle - fewer open/close cycles than repeated setProperty/setArrayProperty
/// calls, and avoids the interleaved-thread stale-state window between separate calls.
+ (BOOL)setProperties:(nonnull NSArray<XMPPropertyWriteEntry *> *)properties
                toPath:(nonnull NSString *)toPath
                 error:(NSError * _Nullable * _Nullable)error;

/// Reads several properties in one open/read/close cycle. The returned array is index-aligned
/// with `properties`: a scalar yields zero or one value, an array yields one entry per item, and
/// an absent property yields an empty array - absence is the ordinary state of most fields.
+ (nullable NSArray<NSArray<NSString *> *> *)getProperties:(nonnull NSArray<XMPPropertyReadEntry *> *)properties
                                                   fromPath:(nonnull NSString *)fromPath
                                                      error:(NSError * _Nullable * _Nullable)error;

/// Writes the first item of the xmpDM:Tracks bag's trackType/trackName fields, creating
/// the Tracks bag and its first (struct-typed) item if none exists yet. Pass an empty
/// string to leave a field unchanged.
+ (BOOL)setTrackType:(nonnull NSString *)trackType
            trackName:(nonnull NSString *)trackName
               toPath:(nonnull NSString *)toPath
                error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
