// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKMetadataBase

/// A field in one container: where a tag value is read from and would be written to.
public struct TagSlot: Hashable, Sendable {
    public enum Field: Hashable, Sendable {
        /// A native tag or INFO field.
        case tag(TagKey)

        /// An iXML field, by ``IXMLTagDescriptor/identifier`` (`"user.TRACKTITLE"`).
        case iXML(String)

        case bext(BEXTDescription.Key)

        /// A top-level XMP property; an `rdf:Alt` reads as its `x-default` item.
        case xmp(XMPPropertyKey)
    }

    public let container: TagContainer
    public let field: Field

    public init(_ container: TagContainer, _ field: Field) {
        self.container = container
        self.field = field
    }
}

// MARK: - Constructors

extension TagSlot {
    /// `key` in each native tag container, and in INFO where the key has an INFO field.
    static func native(_ key: TagKey) -> [TagSlot] {
        var slots = [TagSlot(.id3, .tag(key))]
        if key.infoFrame != nil { slots.append(TagSlot(.riffInfo, .tag(key))) }
        slots.append(TagSlot(.vorbis, .tag(key)))
        slots.append(TagSlot(.mp4, .tag(key)))
        return slots
    }

    static func user(_ xmlTag: String) -> TagSlot {
        TagSlot(.iXMLUser, .iXML("\(IXMLSection.user.rawValue).\(xmlTag)"))
    }

    static func aswg(_ xmlTag: String) -> TagSlot {
        TagSlot(.iXMLASWG, .iXML("\(IXMLSection.aswg.rawValue).\(xmlTag)"))
    }

    /// The binary chunk's field and its mirror in iXML's BEXT section.
    static func bext(_ key: BEXTDescription.Key, iXML xmlTag: String) -> [TagSlot] {
        [TagSlot(.bext, .bext(key)), TagSlot(.iXMLBEXT, .iXML("\(IXMLSection.bext.rawValue).\(xmlTag)"))]
    }

    static func xmp(_ namespace: String, _ path: String) -> TagSlot {
        TagSlot(.xmp, .xmp(XMPPropertyKey(namespace: namespace, path: path)))
    }
}
