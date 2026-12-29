// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKAudioBase
import SPFKMetadata

/// How an alignment treats what a check found.
public struct TagSyncOptions: Hashable, Sendable {
    /// Copies a value the holding containers agree on into those lacking it.
    public var fillMissing: Bool

    /// Adds the chosen containers a file can hold and lacks, so a fill reaches them.
    public var createMissing: Bool

    /// A conflict left as it is takes the value of the first of these holding one; `nil` leaves it.
    public var resolutionOrder: [TagContainer]?

    public var infoGaps: TagInfoGapPolicy

    public init(
        fillMissing: Bool = true,
        createMissing: Bool = false,
        resolutionOrder: [TagContainer]? = nil,
        infoGaps: TagInfoGapPolicy = .reportOnly
    ) {
        self.fillMissing = fillMissing
        self.createMissing = createMissing
        self.resolutionOrder = resolutionOrder
        self.infoGaps = infoGaps
    }

    /// Native tags, then iXML, then BEXT, then XMP.
    public static let defaultResolutionOrder: [TagContainer] = [
        .id3, .vorbis, .mp4, .riffInfo, .cafInfo, .iXMLUser, .iXMLASWG, .bext, .iXMLBEXT, .xmp,
    ]
}

/// One slot an alignment writes.
public struct TagSyncChange: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case fill
        case resolve
    }

    /// The ``TagConcept/id`` of the value.
    public let concept: String
    public let slot: TagSlot

    /// What the slot held when read; `nil` for an empty slot.
    public let before: String?
    public let after: String
    public let kind: Kind

    /// Written as a list of items separated by `;` or `,`.
    public let isList: Bool

    public init(concept: String, slot: TagSlot, before: String?, after: String, kind: Kind, isList: Bool = false) {
        self.concept = concept
        self.slot = slot
        self.before = before
        self.after = after
        self.kind = kind
        self.isList = isList
    }

    /// The list items of ``after``.
    public var items: [String] {
        after.split(whereSeparator: { $0 == ";" || $0 == "," })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

/// What an alignment writes to one file.
public struct TagSyncPlan: Sendable {
    public let url: URL

    /// Containers to add before ``changes`` are written.
    public let created: Set<TagContainer>

    public let changes: [TagSyncChange]

    public var isEmpty: Bool { created.isEmpty && changes.isEmpty }

    public init(url: URL, created: Set<TagContainer> = [], changes: [TagSyncChange] = []) {
        self.url = url
        self.created = created
        self.changes = changes
    }
}

/// Turns a check into the writes that align a file's containers. Plans only; nothing is written.
public enum TagSync {
    /// The containers a file of `fileType` can be given by an alignment: BEXT and iXML where the
    /// format holds them, a stored XMP packet on WAV, MP3 and CAF. A CAF's BEXT is its iXML's.
    public static func creatable(for fileType: AudioFileType?) -> Set<TagContainer> {
        guard let fileType else { return [] }

        var containers = Set<TagContainer>()
        if fileType.supportsBEXT, fileType != .caf { containers.insert(.bext) }
        if fileType.supportsIXML { containers.formUnion([.iXMLUser, .iXMLBEXT]) }
        if StoredXMPPacketWrite.fileTypes.contains(fileType) { containers.insert(.xmp) }
        return containers
    }

    /// `read`'s writes within `containers`.
    ///
    /// - Parameter resolutions: per concept id, the container whose value settles its conflict.
    ///   One holding no value, or a concept not in conflict, is ignored.
    public static func plan(
        _ read: TagContainerRead,
        containers: Set<TagContainer>,
        options: TagSyncOptions,
        resolutions: [String: TagContainer] = [:]
    ) -> TagSyncPlan {
        var values = read.values
        var created = Set<TagContainer>()

        if options.createMissing {
            let fileType = AudioFileType(pathExtension: read.url.pathExtension)
            created = creatable(for: fileType).intersection(containers).subtracting(values.containers)

            // The iXML BEXT section is built from the BEXT chunk, so it comes only with one, except in
            // a CAF, where it is the BEXT.
            if fileType != .caf, !values.containers.contains(.bext), !created.contains(.bext) { created.remove(.iXMLBEXT) }

            values.containers.formUnion(created)
        }

        let report = TagContainerReport(url: read.url, values: values, table: read.table, containers: containers, infoGaps: options.infoGaps)
        let changes = report.concepts.flatMap { changes(for: $0, options: options, resolution: resolutions[$0.concept.id]) }

        let used = created.filter { container in changes.contains { $0.slot.container == container } }
        return TagSyncPlan(url: read.url, created: used, changes: changes)
    }

    private static func changes(for concept: TagConceptReport, options: TagSyncOptions, resolution: TagContainer?) -> [TagSyncChange] {
        let isList = concept.concept.isList

        switch concept.state {
        case .missing:
            guard options.fillMissing, let value = concept.values.first?.value else { return [] }

            return concept.missing.filter { $0.allows(value) }.map {
                TagSyncChange(concept: concept.concept.id, slot: $0, before: nil, after: value, kind: .fill, isList: isList)
            }

        case .conflict:
            let winner = resolution.flatMap { container in concept.values.first { $0.slot.container == container } }
                ?? options.resolutionOrder.flatMap { order in
                    order.lazy.compactMap { container in concept.values.first { $0.slot.container == container } }.first
                }

            guard let winner else { return [] }

            let target = TagValueComparison.normalized(winner.value, isList: isList)

            let differing = concept.values.filter { $0.slot.allows(winner.value) && TagValueComparison.normalized($0.value, isList: isList) != target }
                .map { TagSyncChange(concept: concept.concept.id, slot: $0.slot, before: $0.value, after: winner.value, kind: .resolve, isList: isList) }

            let empty = concept.missing.filter { $0.allows(winner.value) }.map {
                TagSyncChange(concept: concept.concept.id, slot: $0, before: nil, after: winner.value, kind: .resolve, isList: isList)
            }

            return differing + empty

        case .agree, .soft, .rendered, .infoGap:
            return []
        }
    }
}

/// What an alignment wrote into the rows.
public struct TagSyncResult: Sendable {
    /// The plans applied, each change carrying the value it replaced.
    public var applied: [TagSyncPlan] = []

    /// Files whose XMP packet could not be read or written; their other writes stand.
    public var xmpFailures: [URL] = []

    public init(applied: [TagSyncPlan] = [], xmpFailures: [URL] = []) {
        self.applied = applied
        self.xmpFailures = xmpFailures
    }

    public var fillCount: Int { applied.reduce(0) { $0 + $1.changes.count { $0.kind == .fill } } }
    public var resolveCount: Int { applied.reduce(0) { $0 + $1.changes.count { $0.kind == .resolve } } }
}
