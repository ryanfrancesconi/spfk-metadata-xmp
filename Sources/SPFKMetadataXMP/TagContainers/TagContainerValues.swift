// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKMetadata
import SPFKMetadataBase

/// The containers a file holds and the value in each slot read from them.
public struct TagContainerValues: Sendable {
    /// Containers the file holds, readable or not. One absent here has no slots to fill.
    public var containers: Set<TagContainer>

    /// Held containers whose content did not parse; their slots read as nothing and take no part.
    public var unreadable: Set<TagContainer>

    /// Only slots holding text.
    public var values: [TagSlot: String]

    public init(containers: Set<TagContainer> = [], unreadable: Set<TagContainer> = [], values: [TagSlot: String] = [:]) {
        self.containers = containers
        self.unreadable = unreadable
        self.values = values
    }

    /// The values of `table`'s slots in `stored`. A WAV, MP3 or CAF without a stored packet holds no
    /// XMP container.
    public init(_ stored: StoredAudioMetadata, table: TagConceptTable) {
        self.init()
        let slots = table.slots

        if let native = TagContainer.nativeTags(for: stored.fileType), !stored.tags.data.isEmpty {
            containers.insert(native)
            read(stored.tags, into: native, slots: slots)
        }

        if let info = TagContainer.info(for: stored.fileType), !stored.info.data.isEmpty {
            containers.insert(info)
            read(stored.info, into: info, slots: slots)
        }

        if let bext = stored.bext {
            containers.insert(.bext)

            for slot in slots where slot.container == .bext {
                if case let .bext(key) = slot.field { set(bext[key], for: slot) }
            }
        }

        if let iXML = stored.iXML {
            read(iXML: iXML, slots: slots)
        }

        if let packet = stored.xmpPacket {
            containers.insert(.xmp)
            let lists = Set(table.concepts.filter(\.isList).flatMap(\.slots))
            read(xmp: packet, slots: slots, lists: lists)
        }
    }

    // MARK: - Containers

    private mutating func set(_ value: String?, for slot: TagSlot) {
        guard let value, value.contains(where: { !$0.isWhitespace && $0 != "\0" }) else { return }
        values[slot] = value
    }

    private mutating func read(_ tags: TagProperties, into container: TagContainer, slots: [TagSlot]) {
        for slot in slots where slot.container == container {
            if case let .tag(key) = slot.field { set(tags.tags[key], for: slot) }
        }
    }

    private mutating func read(iXML: String, slots: [TagSlot]) {
        let ixml: IXMLMetadata

        do {
            ixml = try IXMLMetadata(xml: iXML)
        } catch {
            Log.error("iXML does not parse:", error)
            unreadable.formUnion([.iXMLUser, .iXMLASWG, .iXMLBEXT])
            containers.formUnion([.iXMLUser, .iXMLASWG, .iXMLBEXT])
            return
        }

        if ixml.userContent != nil { containers.insert(.iXMLUser) }
        if ixml.aswgContent != nil { containers.insert(.iXMLASWG) }
        if ixml.hasBEXTSection { containers.insert(.iXMLBEXT) }

        let descriptors = slots.compactMap { slot -> IXMLTagDescriptor? in
            guard case let .iXML(identifier) = slot.field else { return nil }
            return IXMLTagDescriptor.descriptor(forIdentifier: identifier)
        }

        let read = ixml.valuesByIdentifier(for: descriptors)

        for slot in slots {
            if case let .iXML(identifier) = slot.field { set(read[identifier], for: slot) }
        }
    }

    private mutating func read(xmp packet: String, slots: [TagSlot], lists: Set<TagSlot>) {
        let keyed = slots.compactMap { slot -> (TagSlot, XMPPropertyKey)? in
            guard case let .xmp(key) = slot.field else { return nil }
            return (slot, key)
        }

        guard keyed.isNotEmpty else { return }

        let requests = keyed.map { slot, key in
            XMPPropertyRead(namespace: key.namespace, name: key.localName, isArray: lists.contains(slot))
        }

        do {
            let read = try XMP.getProperties(requests, inPacket: packet)

            // `other` stands for a time signature the property has no name for, so it says nothing.
            for ((slot, key), items) in zip(keyed, read) where key != TagSlot.timeSignature || items != ["other"] {
                set(items.joined(separator: "; "), for: slot)
            }
        } catch {
            Log.error("XMP packet does not parse:", error)
            unreadable.insert(.xmp)
        }
    }
}

extension XMPPropertyKey {
    /// The path without its prefix: `title` for `dc:title`.
    var localName: String {
        path.split(separator: ":", maxSplits: 1).last.map(String.init) ?? path
    }
}

extension IXMLMetadata {
    fileprivate var hasBEXTSection: Bool {
        [bextVersion, bextDescriptionText, bextOriginator, bextOriginatorReference, bextOriginationDate,
         bextOriginationTime, bextCodingHistory, bextUMID].contains { $0 != nil }
    }
}
