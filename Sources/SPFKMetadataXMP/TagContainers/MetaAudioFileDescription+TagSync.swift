// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKMetadata
import SPFKMetadataBase

extension MetaAudioFileDescription {
    /// Writes `changes` into the tags, INFO, BEXT and iXML held in memory, and returns the flags
    /// routing them. XMP slots are left to ``XMP/applying(changes:toPacket:)``.
    ///
    /// A BEXT or iXML slot is written only where the description holds the chunk; a CAF's iXML BEXT
    /// is its BEXT, and is written there. An INFO slot
    /// whose tag already holds the value is queued in ``RIFFInfoFields/tagsToMirror``.
    @discardableResult
    public mutating func apply(_ changes: [TagSyncChange]) -> Set<MetadataDirtyFlag> {
        var flags = Set<MetadataDirtyFlag>()
        var ixml: IXMLMetadata?

        if let iXMLMetadata, changes.contains(where: { $0.slot.container.isIXML }) {
            do {
                ixml = try IXMLMetadata(xml: iXMLMetadata)
            } catch {
                Log.error("iXML does not parse, its slots are not written:", error)
            }
        }

        // Tags before INFO, so an INFO slot sees the tag as this alignment leaves it.
        let ordered = changes.filter { !$0.slot.container.isInfo } + changes.filter { $0.slot.container.isInfo }

        for change in ordered {
            switch (change.slot.container, change.slot.field) {
            case let (.riffInfo, .tag(key)), let (.cafInfo, .tag(key)):
                if tag(for: key) == change.after {
                    guard var fields = riffInfoFields else { continue }
                    fields.tagsToMirror = (fields.tagsToMirror ?? []).union([key])
                    riffInfoFields = fields
                } else {
                    set(tag: key, value: change.after)
                }
                flags.insert(.tags)

            case let (_, .tag(key)):
                set(tag: key, value: change.after)
                flags.insert(.tags)

            case let (.bext, .bext(key)):
                guard bextDescription != nil else { continue }
                bextDescription?[key] = change.after
                flags.insert(.tags)

            case let (container, .iXML(identifier)):
                guard ixml != nil else { continue }

                // Empty only from a caller clearing a slot; a fill or resolve always carries text.
                let value = change.after.isEmpty ? nil : change.after

                if container == .iXMLBEXT, fileType == .caf {
                    guard let key = BEXTDescription.Key(iXMLBEXT: identifier) else { continue }
                    var bext = bextDescription ?? BEXTDescription()
                    bext[key] = value
                    bextDescription = bext
                } else if container == .iXMLBEXT {
                    ixml?.setBEXTSectionValue(value, xmlTag: identifier)
                } else if let descriptor = IXMLTagDescriptor.descriptor(forIdentifier: identifier) {
                    ixml?.setValue(value, for: descriptor)
                }
                flags.insert(.tags)

            case (_, .xmp), (_, .bext):
                continue
            }
        }

        if let ixml { iXMLMetadata = ixml.xml }

        return flags
    }
}

extension XMP {
    /// `changes`' XMP slots written into `packet`, `nil` or empty for a new one. Lists are written
    /// as unordered arrays, `dc:title`, `dc:description` and `dc:rights` as their `x-default`.
    public static func applying(changes: [TagSyncChange], toPacket packet: String?) throws -> String {
        let writes = changes.compactMap { change -> XMPPropertyWrite? in
            guard case let .xmp(key) = change.slot.field else { return nil }

            if change.isList {
                return .array(namespace: key.namespace, name: key.localName, values: change.items)
            }

            if TagSync.languageAlternatives.contains(key.path) {
                return .localized(namespace: key.namespace, name: key.localName, value: change.after)
            }

            return .simple(namespace: key.namespace, name: key.localName, value: change.after)
        }

        return try applying(writes, toPacket: packet)
    }
}

extension TagSync {
    static let languageAlternatives: Set<String> = ["dc:title", "dc:description", "dc:rights"]
}

extension TagContainer {
    var isIXML: Bool {
        self == .iXMLUser || self == .iXMLASWG || self == .iXMLBEXT
    }
}

extension IXMLMetadata {
    /// The BEXT section's fields an alignment writes, by identifier (`"bext.BWF_ORIGINATOR"`).
    fileprivate mutating func setBEXTSectionValue(_ value: String?, xmlTag identifier: String) {
        switch identifier.split(separator: ".").last.map(String.init) {
        case "BWF_DESCRIPTION": bextDescriptionText = value
        case "BWF_ORIGINATOR": bextOriginator = value
        case "BWF_ORIGINATION_DATE": bextOriginationDate = value
        case "BWF_CODING_HISTORY": bextCodingHistory = value
        default: break
        }
    }
}

extension BEXTDescription.Key {
    /// The field an iXML BEXT slot's identifier (`"bext.BWF_ORIGINATOR"`) names.
    fileprivate init?(iXMLBEXT identifier: String) {
        switch identifier.split(separator: ".").last.flatMap({ IXMLElement(rawValue: String($0)) }) {
        case .bextDescription: self = .description
        case .bextOriginator: self = .originator
        case .bextOriginationDate: self = .originationDate
        case .bextCodingHistory: self = .codingHistory
        default: return nil
        }
    }
}
