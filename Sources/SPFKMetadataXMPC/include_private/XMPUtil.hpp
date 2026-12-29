// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

#pragma once

#include <iostream>
#include <string>
#include <utility>
#include <vector>

#include "XMPLifecycleCXX.hpp"

/// Describes one property to write in a batch `setXMPProperties` call.
/// `isRemoval` deletes the property; otherwise `isArray` selects between a single value
/// (`values[0]`, see `setScalarProperty`) and the array replace path (`DeleteProperty` +
/// `AppendArrayItem` per value).
struct XMPPropertyWrite {
    std::string ns;
    std::string propName;
    std::vector<std::string> values;
    bool isArray;

    /// Writes an array as an `rdf:Seq` rather than an `rdf:Bag`.
    bool isOrdered = false;

    /// Writes an array in the form the property already has, `rdf:Bag` when absent, in place of
    /// `isOrdered`. Throws when the property exists in another form, `rdf:Alt` included.
    bool keepsExistingForm = false;

    /// Writes the single value as the `x-default` entry of an `rdf:Alt` language alternative.
    bool isLocalized = false;

    /// Removes the property outright rather than writing a value, via `DeleteProperty`.
    ///
    /// An empty value is not a removal: it stores a literal empty value. `DeleteProperty` takes
    /// the whole subtree, so a language alternative is cleared in every language.
    ///
    /// Takes precedence over `values`/`isArray` when set, so a caller cannot ask for both.
    bool isRemoval = false;

    /// When set, `propName` is a field of this struct, in the same namespace, written with
    /// `SetStructField` or removed with `DeleteStructField`.
    std::string structName;
};

class XMPUtil {
public:
    /// A schema namespace and a top-level property path within it, such as `xmpDM:scene`.
    using PropertyKey = std::pair<std::string, std::string>;

private:
    /// Parses an RDF/XML string into a new `SXMPMeta` in one `ParseFromBuffer` call.
    ///
    /// - Parameter string: string to parse
    static SXMPMeta createXMPFromRDF(const std::string& rdfString);

    /// Parses `xmlString` into `meta`, failing when it holds no properties.
    ///
    /// The toolkit's parser accepts empty or non-XMP text without an error and returns an empty
    /// tree, which written whole would erase the file's packet.
    static bool parsePacket(const std::string& xmlString, SXMPMeta* meta, std::string* errorMessage);

    /// Writes one value, as a language alternative's `x-default` entry when `isLocalized` is set
    /// or the existing node already is an `rdf:Alt`, and as a simple value otherwise.
    ///
    /// `SetProperty` throws on an `rdf:Alt` ("Composite nodes can't have values"), and
    /// `SetLocalizedText` throws on an existing simple value, which is deleted first. Other
    /// languages keep their entries unless they held the old `x-default` text, which is updated too.
    static void setScalarProperty(
        SXMPMeta& meta,
        const std::string& ns,
        const std::string& propName,
        const std::string& value,
        bool isLocalized
    );

    /// The top-level properties whose subtrees differ between the two trees, including those
    /// present in only one.
    static std::vector<PropertyKey> changedTopLevelProperties(const SXMPMeta& baseline, const SXMPMeta& edited);

    /// Replaces each of `keys` in `current` with `edited`'s subtree, removing it where `edited`
    /// lacks it.
    static void applyTopLevelProperties(const SXMPMeta& edited, SXMPMeta* current, const std::vector<PropertyKey>& keys);

public:
    /// Reads the file's packet into `xml`.
    ///
    /// Returns false when the file cannot be read, with `errorMessage` saying why. Returns true
    /// with `hasPacket` false when it was read and holds no XMP.
    static bool getXMP(const std::string& filePath, std::string* xml, bool* hasPacket, std::string* errorMessage);

    /// One property to read in a batch `getXMPProperties` call.
    struct XMPPropertyRead {
        std::string ns;
        std::string propName;
        /// Read every item of an `rdf:Bag`/`rdf:Seq` rather than a single value.
        bool isArray;
        /// When set, `propName` is a field of this struct, in the same namespace.
        std::string structName;
    };

    /// Reads several properties in one open/read/close cycle.
    ///
    /// Results are index-aligned with `requests`: a scalar yields zero or one value, an array
    /// yields one entry per item, and a property that is absent yields an empty vector -- absence
    /// is not an error, it is the ordinary state of most fields on most files.
    ///
    /// `GetProperty` reads the shape; an alt-text value is then read with `GetLocalizedText`.
    static bool getXMPProperties(
        const std::string& filePath,
        const std::vector<XMPPropertyRead>& requests,
        std::vector<std::vector<std::string>>* results,
        std::string* errorMessage
    );

    /// `getXMPProperties` over a packet string rather than a file.
    static bool getPacketProperties(
        const std::string& packet,
        const std::vector<XMPPropertyRead>& requests,
        std::vector<std::vector<std::string>>* results,
        std::string* errorMessage
    );

    /// The top-level properties that differ between `baseline` (null when there was none) and
    /// `edited`.
    static bool changedXMPProperties(
        const std::string* baseline,
        const std::string& edited,
        std::vector<PropertyKey>* changed,
        std::string* errorMessage
    );

    /// `applyXMPChanges` in memory: applies the properties that differ between `baseline` and
    /// `edited` onto `current` (null for an empty packet) and serializes the result with the
    /// packet wrapper and the toolkit's default padding. `merged` is empty when the result holds
    /// no properties.
    static bool mergeXMPChanges(
        const std::string* baseline,
        const std::string& edited,
        const std::string* current,
        std::string* merged,
        std::string* errorMessage
    );

    /// `packet` with each of `keys` replaced by `source`'s (null for none), or removed where
    /// `source` lacks it, serialized as `mergeXMPChanges` does.
    static bool replacePacketProperties(
        const std::vector<PropertyKey>& keys,
        const std::string* source,
        const std::string& packet,
        std::string* result,
        std::string* errorMessage
    );

    /// Applies `properties` to `packet` (null for an empty one) in memory and serializes the
    /// result as `mergeXMPChanges` does. Properties not written are kept. `result` is empty when
    /// the packet holds no properties afterwards. A packet holding no properties is refused.
    static bool applyPropertyWrites(
        const std::string* packet,
        const std::vector<XMPPropertyWrite>& properties,
        std::string* result,
        std::string* errorMessage
    );

    /// A JPEG's standard packet with its extended packet merged back in, serialized as
    /// `mergeXMPChanges` does.
    static bool mergeJPEGExtension(
        const std::string& standard,
        const std::string& extension,
        std::string* merged,
        std::string* errorMessage
    );

    /// `packet` split for a JPEG: a standard packet that fits one segment and, when needed, the
    /// extended packet and its digest, both empty otherwise.
    static bool packageForJPEG(
        const std::string& packet,
        std::string* standard,
        std::string* extended,
        std::string* digest,
        std::string* errorMessage
    );

    /// Replaces the file's packet with the xml string.
    ///
    /// The toolkit also rewrites the native metadata the packet mirrors (BEXT, INFO, iXML, ID3,
    /// TIFF tags, MPEG-4 `cprt` and timecode), deleting what the packet lacks.
    ///
    /// - Parameters:
    ///   - xmlString: xml
    ///   - filePath: path to the file
    ///   - errorMessage: if non-null and the call fails, receives a description of the
    ///     actual failure (the caught `XMP_Error`'s message, or the specific open/put
    ///     failure reason) - otherwise left untouched.
    static bool writeXMP(const std::string& xmlString, const std::string& filePath, std::string* errorMessage = nullptr);

    /// Applies the top-level properties that differ between `baseline` and `edited` to the file's
    /// current packet, in one open/read/write/close cycle. A property in `baseline` but not in
    /// `edited` is removed; properties equal in both are left as the file has them.
    ///
    /// - Parameters:
    ///   - baseline: the packet the edit started from, or null when the file had none
    ///   - edited: the edited packet; refused when it holds no properties
    ///   - errorMessage: see `writeXMP`.
    static bool applyXMPChanges(
        const std::string* baseline,
        const std::string& edited,
        const std::string& filePath,
        std::string* errorMessage = nullptr
    );

    /// Removes every top-level property except those the MPEG-4 handler mirrors from native
    /// metadata, which the put would otherwise delete from the file. Refused, leaving the file
    /// untouched, for any format but the MPEG-4 family.
    static bool removeXMP(const std::string& filePath, std::string* errorMessage = nullptr);

    /// Sets a single simple-value XMP property, preserving all other existing content.
    /// Loads the existing XMP packet first (load-then-mutate-then-put), unlike `writeXMP`
    /// which blindly overwrites the whole packet.
    ///
    /// - Parameters:
    ///   - filePath: path to the file
    ///   - ns: schema namespace URI
    ///   - propName: property name (may include a registered prefix, e.g. "xmpDM:scene")
    ///   - value: the new property value
    ///   - errorMessage: see `writeXMP`.
    static bool setXMPProperty(
        const std::string& filePath,
        const std::string& ns,
        const std::string& propName,
        const std::string& value,
        std::string* errorMessage = nullptr
    );

    /// Replaces a whole array-value XMP property (e.g. `dc:subject`), preserving all other
    /// existing content. Clears any existing items for `propName` first, then appends `values`
    /// in order - "replace with this new set" semantics, not incremental append.
    ///
    /// - Parameters:
    ///   - filePath: path to the file
    ///   - ns: schema namespace URI
    ///   - propName: array property name
    ///   - values: the new full set of array item values, in order
    ///   - arrayForm: kXMP_PropArrayIsOrdered or kXMP_PropArrayIsUnordered.
    ///   - errorMessage: see `writeXMP`.
    static bool setXMPArrayProperty(
        const std::string& filePath,
        const std::string& ns,
        const std::string& propName,
        const std::vector<std::string>& values,
        XMP_OptionBits arrayForm,
        std::string* errorMessage = nullptr
    );

    /// Writes multiple properties (simple and/or array) in a single OpenFile/GetXMP/
    /// [mutations]/PutXMP/CloseFile cycle - fewer open/close cycles than calling
    /// setXMPProperty/setXMPArrayProperty repeatedly, and avoids the interleaved-thread
    /// stale-state window between separate calls.
    ///
    /// - Parameters:
    ///   - filePath: path to the file
    ///   - properties: the properties to write; an array is an `rdf:Seq` when its
    ///     `isOrdered` is set and an `rdf:Bag` otherwise, see XMPPropertyWrite
    ///   - errorMessage: see `writeXMP`.
    static bool setXMPProperties(
        const std::string& filePath,
        const std::vector<XMPPropertyWrite>& properties,
        std::string* errorMessage = nullptr
    );

    /// Writes the first item of the `xmpDM:Tracks` bag's `trackType`/`trackName` fields,
    /// creating the `Tracks` bag and its first (struct-typed) item if none exists yet -
    /// mirroring `XMPDynamicMedia`'s read path, which already only ever looks at the first
    /// track entry found. Pass an empty string to leave a field unchanged (skips that
    /// SetProperty call rather than writing an empty value over an existing one).
    ///
    /// - Parameter errorMessage: see `writeXMP`.
    static bool setXMPTrackInfo(
        const std::string& filePath,
        const std::string& trackType,
        const std::string& trackName,
        std::string* errorMessage = nullptr
    );

private:
    /// Applies one write to `meta`; see `XMPPropertyWrite`.
    static void applyPropertyWrite(SXMPMeta& meta, const XMPPropertyWrite& property);

    /// The array form `property` keeps; see `XMPPropertyWrite::keepsExistingForm`.
    static XMP_OptionBits existingArrayForm(const SXMPMeta& meta, const XMPPropertyWrite& property);

    /// Reads each request from `meta`, index-aligned; see `getXMPProperties`.
    static void readProperties(
        const SXMPMeta& meta,
        const std::vector<XMPPropertyRead>& requests,
        std::vector<std::vector<std::string>>* results
    );
};
