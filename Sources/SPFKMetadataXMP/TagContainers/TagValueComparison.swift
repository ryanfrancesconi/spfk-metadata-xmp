// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation

/// The rules deciding whether two copies of a value are the same.
enum TagValueComparison {
    /// Without NULs, edge whitespace and repeated inner whitespace. A list as its distinct
    /// lowercased items, sorted.
    static func normalized(_ value: String, isList: Bool) -> String {
        let text = value.replacingOccurrences(of: "\0", with: "")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")

        guard isList else { return text }

        let items = text.split(whereSeparator: { $0 == ";" || $0 == "," })
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }

        return Set(items).sorted().joined(separator: ";")
    }

    /// Letters and digits only, lowercased.
    static func soft(_ value: String) -> String {
        String(String.UnicodeScalarView(value.lowercased().unicodeScalars.filter(CharacterSet.alphanumerics.contains)))
    }

    static func state(of held: [TagSlotValue], concept: TagConcept, missing: [TagSlot]) -> TagConceptState {
        let normalized = held.map { (container: $0.slot.container, value: normalized($0.value, isList: concept.isList)) }
        let distinct = Set(normalized.map(\.value))

        if distinct.count == 1 {
            return missing.isEmpty ? .agree : .missing(in: missing)
        }

        if !concept.isList, Set(distinct.map(soft)).count == 1 {
            return .soft
        }

        if isTruncation(normalized) {
            return .rendered
        }

        if !concept.renderingContainers.isEmpty {
            let inside = Set(normalized.filter { concept.renderingContainers.contains($0.container) }.map(\.value))
            let outside = Set(normalized.filter { !concept.renderingContainers.contains($0.container) }.map(\.value))

            if inside.count >= 2, outside.count <= 1, outside.isSubset(of: inside) {
                return .rendered
            }
        }

        return .conflict
    }

    /// The size of a BEXT chunk's description, in bytes.
    static let bextDescriptionSize = 256

    /// Whether the BEXT copies are the other copies cut at the chunk's description size, and the
    /// others agree.
    private static func isTruncation(_ normalized: [(container: TagContainer, value: String)]) -> Bool {
        let bextFamily: Set<TagContainer> = [.bext, .iXMLBEXT]
        let cut = Set(normalized.filter { bextFamily.contains($0.container) }.map(\.value))
        let others = Set(normalized.filter { !bextFamily.contains($0.container) }.map(\.value))

        guard others.count == 1, let full = others.first, full.utf8.count > bextDescriptionSize, cut.isNotEmpty else { return false }

        // Whitespace collapsed by normalizing can shorten the cut copy by a few bytes.
        return cut.allSatisfy { $0 == full || full.hasPrefix($0) && $0.utf8.count > bextDescriptionSize - 8 }
    }
}
