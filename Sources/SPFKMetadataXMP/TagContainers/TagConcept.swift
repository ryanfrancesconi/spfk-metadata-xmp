// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKMetadataBase

/// One piece of information a file can hold in several containers, and the slot holding it in each.
public struct TagConcept: Identifiable, Hashable, Sendable {
    /// Stable, for naming the concept to a caller (`"title"`, `"catID"`).
    public let id: String

    /// In order of preference for display.
    public let slots: [TagSlot]

    /// Compared as an unordered set of items separated by `;` or `,`, ignoring case.
    public let isList: Bool

    /// Containers whose copies are written in their own style by convention, so a difference
    /// confined to them is ``TagConceptState/rendered`` rather than a conflict.
    public let renderingContainers: Set<TagContainer>

    public init(_ id: String, _ slots: [TagSlot], isList: Bool = false, renderingContainers: Set<TagContainer> = []) {
        self.id = id
        self.slots = slots
        self.isList = isList
        self.renderingContainers = renderingContainers
    }
}

/// Which convention an XMP property used two ways follows.
public enum TagReading: String, CaseIterable, Codable, Sendable {
    /// The Adobe toolkit's own mapping.
    case adobe

    /// Soundminer's and BaseHead's, which sound libraries follow.
    case soundminer
}

/// A slot whose meaning depends on the writer. It is compared against each reading's slots and
/// reported, but never filled or resolved.
public struct TagContestedSlot: Hashable, Sendable {
    public let slot: TagSlot
    public let readings: [TagReading: [TagSlot]]

    public init(_ slot: TagSlot, readings: [TagReading: [TagSlot]]) {
        self.slot = slot
        self.readings = readings
    }
}

/// The concepts and contested slots checked for one kind of file.
public struct TagConceptTable: Sendable {
    public let concepts: [TagConcept]
    public let contested: [TagContestedSlot]

    public init(concepts: [TagConcept], contested: [TagContestedSlot] = []) {
        self.concepts = concepts
        self.contested = contested
    }

    /// Every slot either list reads.
    public var slots: [TagSlot] {
        var seen = Set<TagSlot>()
        let all = concepts.flatMap(\.slots) + contested.flatMap { [$0.slot] + $0.readings.values.flatMap(\.self) }
        return all.filter { seen.insert($0).inserted }
    }
}
