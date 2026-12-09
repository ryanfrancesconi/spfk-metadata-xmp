// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKMetadataImage

/// A whole-packet edit judged property by property against an ``XMPOwnership``: what it changes,
/// and what it may not.
///
/// An edit is written only when nothing is refused, so a refusal costs the whole packet, never part
/// of it.
public struct XMPPacketReview: Sendable {
    public struct Refusal: Sendable, Hashable {
        /// `prefix:Name`, or `prefix:Struct/prefix:Field` for one field of a struct.
        public let property: String
        public let reason: String

        public init(property: String, reason: String) {
            self.property = property
            self.reason = reason
        }
    }

    /// The top-level properties the edit changes, in the order the toolkit reports them.
    public private(set) var changed: [String] = []
    public private(set) var refused: [Refusal] = []

    /// Properties of namespaces nothing models that the packet holds and the edit leaves as found.
    public private(set) var preservedUnknown = 0

    public var isAccepted: Bool { refused.isEmpty }

    /// - Parameters:
    ///   - current: the packet the edit replaces, `""` for none.
    ///   - productionFieldsOnly: the file saves the six Production fields and nothing else.
    ///   - allowRemoving: `prefix:Name` paths of another app's properties the edit may remove.
    /// - Throws: when either packet can't be read by the toolkit.
    public init(
        current: String,
        edited: String,
        ownership: XMPOwnership,
        productionFieldsOnly: Bool = false,
        allowRemoving: Set<String> = []
    ) throws {
        let baseline = current.trimmed.isEmpty ? nil : current
        let keys = try XMP.changedProperties(from: baseline, to: edited)
        let editedKeys = Set(try XMP.changedProperties(from: nil, to: edited))
        let currentKeys = try baseline.map { try XMP.changedProperties(from: nil, to: $0) } ?? []

        for key in keys {
            let isRemoval = !editedKeys.contains(key)

            let owned = try ownersOfChange(key, ownership: ownership, current: baseline, edited: edited)
            let outsideCapability = productionFieldsOnly && !Self.productionKeys.contains(key)
            var keyRefusals: [Refusal] = []

            for (path, owner) in owned {
                switch owner {
                case let .field(identifier):
                    keyRefusals.append(Refusal(property: path, reason: "written by the field \(identifier); use set_fields"))
                case _ where outsideCapability:
                    keyRefusals.append(Refusal(property: path, reason: Self.productionFieldsOnlyReason))
                case .readOnly:
                    keyRefusals.append(Refusal(property: path, reason: "read-only"))
                case .unknown where isRemoval && !allowRemoving.contains(key.path):
                    keyRefusals.append(Refusal(property: path, reason: "another app's property; name it in allowRemoving to remove it"))
                case .unknown, .xmp:
                    break
                }
            }

            if keyRefusals.isEmpty, !isRemoval, let reason = try Self.valueFormRefusal(key, ownership: ownership, edited: edited) {
                keyRefusals.append(Refusal(property: key.path, reason: reason))
            }

            if keyRefusals.isEmpty { changed.append(key.path) } else { refused += keyRefusals }
        }

        let changedKeys = Set(keys)
        preservedUnknown = currentKeys.filter { !changedKeys.contains($0) && ownership.owners(of: $0) == [.unknown] }.count
    }

    /// The owner answering for each part of `key` the edit changed: one per changed modeled field of
    /// a struct, else the property's own.
    private func ownersOfChange(
        _ key: XMPPropertyKey,
        ownership: XMPOwnership,
        current: String?,
        edited: String
    ) throws -> [(path: String, owner: XMPPropertyOwner)] {
        let fields = ownership.properties.filter { $0.key == key && $0.structField != nil }
        guard fields.isNotEmpty else { return ownership.owners(of: key).map { (key.path, $0) } }

        let before = current.flatMap { ImageXMP.readMetadata(fromPacket: $0) } ?? XMPMetadata()
        guard let after = ImageXMP.readMetadata(fromPacket: edited) else {
            throw XMPReadError.readFailed("The edited packet can't be read")
        }

        let changedFields = fields.filter { property in
            guard let field = XMPField.allCases.first(where: { $0.structName != nil && property.structField == "\($0.prefix):\($0.localName)" }) else {
                return false
            }
            return before.values(for: field) != after.values(for: field)
        }.map { ($0.path, $0.owner) }

        // A change only to a part nothing models still rewrites a struct the product writes.
        return changedFields.isEmpty ? [(key.path, .readOnly)] : changedFields
    }

    /// Why the edited value of a date property is not one, or nil when it is or the property is no date.
    private static func valueFormRefusal(_ key: XMPPropertyKey, ownership: XMPOwnership, edited: String) throws -> String? {
        guard ownership.properties.contains(where: { $0.key == key && $0.structField == nil && $0.valueType == .date }) else { return nil }

        let name = key.path.split(separator: ":", maxSplits: 1).last.map(String.init) ?? key.path
        let values = try XMP.getProperties([XMPPropertyRead(namespace: key.namespace, name: name)], inPacket: edited).first ?? []

        guard let value = values.first, !XMPDate.isValid(value) else { return nil }
        return "takes \(XMPDate.form)"
    }

    static let productionFieldsOnlyReason = "this file saves only the six Production fields (xmpDM: cameraAngle, cameraModel, logComment, scene, shotDate, shotLocation)"

    static let productionKeys = Set(XMPEdit.productionElements.map {
        XMPPropertyKey(namespace: "http://ns.adobe.com/xmp/1.0/DynamicMedia/", path: $0.rawValue)
    })
}
