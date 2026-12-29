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

// MARK: - Closed choices

extension TagSlot {
    /// Properties whose XMP schema allows only these values, beside `other`.
    private static let closedChoices: [XMPPropertyKey: Set<String>] = [
        timeSignature: ["2/4", "3/4", "4/4", "5/4", "7/4", "6/8", "9/8", "12/8"],
    ]

    static let timeSignature = XMPPropertyKey(namespace: "http://ns.adobe.com/xmp/1.0/DynamicMedia/", path: "xmpDM:timeSignature")

    /// Whether the slot's container allows `value` in it. One that does not is neither filled with
    /// it nor reported as missing it.
    func allows(_ value: String) -> Bool {
        guard case let .xmp(key) = field, let choices = Self.closedChoices[key] else { return true }
        return choices.contains(value)
    }
}

// MARK: - Constructors

extension TagSlot {
    /// `key` in each native tag container, and in each INFO that has a field for it.
    static func native(_ key: TagKey) -> [TagSlot] {
        var slots = [TagSlot(.id3, .tag(key))]
        slots += [TagContainer.riffInfo, .cafInfo].filter { $0.hasInfoField(for: key) }.map { TagSlot($0, .tag(key)) }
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
