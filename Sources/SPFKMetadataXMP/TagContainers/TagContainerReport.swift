// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase

/// How a concept's copies compare across the containers checked.
public enum TagConceptState: Hashable, Sendable {
    /// Every slot holds the same value.
    case agree

    /// The slots holding a value agree; these slots, in containers the file holds, are empty.
    case missing(in: [TagSlot])

    /// The values differ only in case, spacing or punctuation.
    case soft

    /// The values differ only between ``TagConcept/renderingContainers``, each in its own style.
    case rendered

    /// The copies agree, and the only empty slots are INFO fields whose ID3 tag holds the value,
    /// reported under ``TagInfoGapPolicy/reportOnly``.
    case infoGap

    case conflict
}

public struct TagSlotValue: Hashable, Sendable {
    public let slot: TagSlot
    public let value: String
}

/// One concept's copies in one file.
public struct TagConceptReport: Hashable, Sendable {
    public let concept: TagConcept

    /// The slots holding a value, in the concept's order.
    public let values: [TagSlotValue]

    /// Empty slots in containers the file holds, whatever the ``state``: what a fill writes.
    public let missing: [TagSlot]

    /// Empty INFO slots whose ID3 tag holds the value, under ``TagInfoGapPolicy/reportOnly``;
    /// never among ``missing``.
    public let infoGaps: [TagSlot]

    public let state: TagConceptState
}

/// A contested slot's value and the readings it matches.
public struct TagContestedReport: Hashable, Sendable {
    public let contested: TagContestedSlot
    public let value: String

    /// Empty when it matches no reading; both when the readings' slots hold the same text.
    public let follows: Set<TagReading>
}

/// A file's concepts compared across the chosen containers it holds.
public struct TagContainerReport: Sendable {
    public let url: URL

    /// The chosen containers the file holds.
    public let containers: Set<TagContainer>

    /// Of those, the ones whose content did not parse.
    public let unreadable: Set<TagContainer>

    /// Every concept with a value and slots in at least two of ``containers``, agreeing or not. ID3
    /// and INFO are saved from the same tags, so they count as one unless their values differ.
    public let concepts: [TagConceptReport]

    public let contested: [TagContestedReport]

    /// Compares `values` within `chosen`: a slot in another container is neither read nor reported.
    /// A contested slot is checked against its readings' slots in every container, since it is
    /// reported for information and never written.
    public init(
        url: URL,
        values: TagContainerValues,
        table: TagConceptTable,
        containers chosen: Set<TagContainer>,
        infoGaps: TagInfoGapPolicy = .reportOnly
    ) {
        self.url = url
        containers = values.containers.intersection(chosen)
        unreadable = values.unreadable.intersection(containers)

        let readable = containers.subtracting(unreadable)

        concepts = table.concepts.compactMap { concept in
            Self.compare(concept, values: values, in: readable, infoGaps: infoGaps)
        }

        contested = table.contested.compactMap { contested in
            guard readable.contains(contested.slot.container),
                  let value = values.values[contested.slot] else { return nil }

            let normalized = TagValueComparison.normalized(value, isList: false)

            let follows = contested.readings.compactMap { reading, slots in
                slots.contains { slot in
                    values.values[slot].map { TagValueComparison.normalized($0, isList: false) } == normalized
                } ? reading : nil
            }

            return TagContestedReport(contested: contested, value: value, follows: Set(follows))
        }
    }

    private static func compare(
        _ concept: TagConcept,
        values: TagContainerValues,
        in readable: Set<TagContainer>,
        infoGaps policy: TagInfoGapPolicy
    ) -> TagConceptReport? {
        let slots = concept.slots.filter { readable.contains($0.container) }
        guard Set(slots.map(\.container)).count >= 2 else { return nil }

        let held = slots.compactMap { slot in values.values[slot].map { TagSlotValue(slot: slot, value: $0) } }
        guard held.isNotEmpty else { return nil }

        let empty = slots.filter { slot in values.values[slot] == nil && held.contains { slot.allows($0.value) } }
        let gaps = policy == .fill ? [] : empty.filter { slot in
            slot.container == .riffInfo && values.values[TagSlot(.id3, slot.field)] != nil
        }
        let missing = empty.filter { !gaps.contains($0) }
        let infoGaps = policy == .reportOnly ? gaps : []

        var state = TagValueComparison.state(of: held, concept: concept, missing: missing)
        if state == .agree, infoGaps.isNotEmpty { state = .infoGap }

        let saveGroups = Set(slots.map { $0.container == .riffInfo ? TagContainer.id3 : $0.container })
        if saveGroups.count < 2 {
            switch state {
            case .agree, .missing, .infoGap: return nil
            case .soft, .rendered, .conflict: break
            }
        }

        return TagConceptReport(concept: concept, values: held, missing: missing, infoGaps: infoGaps, state: state)
    }
}

extension TagContainerReport {
    /// Whether any concept is anything but ``TagConceptState/agree``.
    public var hasDifferences: Bool {
        concepts.contains { $0.state != .agree }
    }
}
