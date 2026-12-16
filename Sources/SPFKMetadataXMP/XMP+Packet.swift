// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKMetadataImage
import SPFKMetadataXMPC

/// A schema namespace and a top-level property path within it, such as `xmpDM:scene`.
public struct XMPPropertyKey: Hashable, Sendable {
    public let namespace: String
    public let path: String

    public init(namespace: String, path: String) {
        self.namespace = namespace
        self.path = path
    }
}

/// Packet operations that open no file, for a caller storing the packet itself.
public extension XMP {
    /// ``applyChanges(from:to:url:)`` in memory: the top-level properties that differ between
    /// `baseline` and `edited` are applied onto `current`.
    ///
    /// - Returns: the merged packet with its wrapper and padding, ready to embed, or `nil` when
    ///   it holds no properties.
    static func merging(changesFrom baseline: String?, to edited: String, onto current: String?) throws -> String? {
        XMPLifecycle.ensureInitialized()

        let merged = try XMPPacket.mergeChanges(fromBaseline: baseline, edited: edited, onto: current)
        return merged.isEmpty ? nil : merged
    }

    /// The top-level properties that differ between `baseline` (`nil` for none) and `edited`.
    static func changedProperties(from baseline: String?, to edited: String) throws -> [XMPPropertyKey] {
        XMPLifecycle.ensureInitialized()

        return try XMPPacket.changedProperties(fromBaseline: baseline, edited: edited).compactMap { pair in
            guard pair.count == 2 else { return nil }
            return XMPPropertyKey(namespace: pair[0], path: pair[1])
        }
    }

    /// ``setProperties(_:url:)`` over a packet string: `properties` applied to `packet`, `nil` or
    /// empty for a new one. Properties not written are kept.
    ///
    /// - Returns: the packet with its wrapper and padding, or an empty string when it holds no
    ///   properties. Throws for a non-empty `packet` holding no XMP properties.
    static func applying(_ properties: [XMPPropertyWrite], toPacket packet: String?) throws -> String {
        XMPLifecycle.ensureInitialized()

        let current = packet?.isEmpty == false ? packet : nil
        return try XMPPacket.applyProperties(properties.map(\.entry), toPacket: current)
    }

    /// A JPEG's standard packet with its extended packet merged back in, `nil` when it holds no
    /// properties.
    static func mergingJPEGExtension(_ extended: String, into standard: String) throws -> String? {
        XMPLifecycle.ensureInitialized()

        let merged = try XMPPacket.mergeJPEGStandard(standard, extension: extended)
        return merged.isEmpty ? nil : merged
    }

    /// `packet` split for a JPEG: a standard packet that fits one segment, and the rest with its
    /// digest when it does not.
    static func packagedForJPEG(_ packet: String) throws -> (standard: String, extended: ImageXMP.ExtendedPacket?) {
        XMPLifecycle.ensureInitialized()

        let parts = try XMPPacket.package(forJPEG: packet)
        guard parts.count == 3 else { throw XMPReadError.readFailed("The toolkit did not package the packet for a JPEG") }

        return (parts[0], parts[1].isEmpty ? nil : ImageXMP.ExtendedPacket(packet: parts[1], digest: parts[2]))
    }

    /// ``getProperties(_:url:)`` over a packet string.
    static func getProperties(_ requests: [XMPPropertyRead], inPacket packet: String) throws -> [[String]] {
        XMPLifecycle.ensureInitialized()

        let entries = requests.map {
            XMPPropertyReadEntry(namespace: $0.namespace, propName: $0.name, isArray: $0.isArray)
        }

        return try XMPPacket.getProperties(entries, inPacket: packet)
    }
}
