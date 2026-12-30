// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKMetadataXMPC

/// One top-level property that differs between two packets, with its text in each.
public struct XMPPropertyChange: Hashable, Sendable {
    public let key: XMPPropertyKey

    /// The text before and after: one value, or an array's items. Empty when that packet lacks the
    /// property, and for a struct, which has no text of its own.
    public let before: [String]

    public let after: [String]

    public let isRemoval: Bool
}

extension XMP {
    /// The changes from `baseline` (`nil` for none) to `edited`, by property path.
    public static func propertyChanges(from baseline: String?, to edited: String) throws -> [XMPPropertyChange] {
        let keys = try changedProperties(from: baseline, to: edited).sorted { $0.path.standardCompare(with: $1.path) }
        guard keys.isNotEmpty else { return [] }

        let remaining = Set(try changedProperties(from: nil, to: edited))
        let before = try baseline.map { try text(of: keys, inPacket: $0) } ?? [:]
        let after = try text(of: keys, inPacket: edited)

        return keys.map {
            XMPPropertyChange(key: $0, before: before[$0] ?? [], after: after[$0] ?? [], isRemoval: !remaining.contains($0))
        }
    }

    /// `packet` with each of `keys` as `source` (`nil` for none) holds it, or removed where it
    /// holds none.
    ///
    /// - Returns: the packet with its wrapper and padding, or an empty string when it holds no
    ///   properties.
    public static func replacing(_ keys: [XMPPropertyKey], from source: String?, inPacket packet: String) throws -> String {
        XMPLifecycle.ensureInitialized()

        return try XMPPacket.replaceProperties(keys.map { [$0.namespace, $0.path] }, fromPacket: source, inPacket: packet)
    }

    /// Read as single values first, then as arrays what had none, since the toolkit answers only
    /// for the shape a property has.
    private static func text(of keys: [XMPPropertyKey], inPacket packet: String) throws -> [XMPPropertyKey: [String]] {
        var result: [XMPPropertyKey: [String]] = [:]

        for isArray in [false, true] {
            let missing = keys.filter { result[$0] == nil }
            let values = try getProperties(
                missing.map { XMPPropertyRead(namespace: $0.namespace, name: $0.localName, isArray: isArray) }, inPacket: packet
            )

            for (key, items) in zip(missing, values) {
                let items = items.filter(\.isNotEmpty)
                if items.isNotEmpty { result[key] = items }
            }
        }

        return result
    }
}
