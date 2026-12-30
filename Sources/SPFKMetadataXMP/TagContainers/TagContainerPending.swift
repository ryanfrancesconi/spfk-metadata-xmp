// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKAudioBase
import SPFKBase
import SPFKMetadata
import SPFKMetadataBase

/// A row's unsaved edits, laid over its file's containers so a check compares what the row shows.
public enum TagContainerPending: Sendable {
    /// An audio row's description and the flags routing its save.
    case audio(MetaAudioFileDescription, dirtyFlags: Set<MetadataDirtyFlag>)
}

/// A file to check, and the unsaved edits its row holds.
public struct TagContainerSource: Sendable {
    public let url: URL
    public let pending: TagContainerPending?

    public init(url: URL, pending: TagContainerPending? = nil) {
        self.url = url
        self.pending = pending
    }
}

extension StoredAudioMetadata {
    /// The containers as a save of `description` under `dirtyFlags` leaves them.
    ///
    /// Under `.tags`, a tag differing from the file's is written to ID3 and INFO alike, and BEXT
    /// and iXML are the description's, a CAF's BEXT within its iXML; under `.xmp`, so is the packet. INFO fields queued in
    /// ``RIFFInfoFields/tagsToMirror`` read as filled.
    public func overlaying(_ description: MetaAudioFileDescription, dirtyFlags: Set<MetadataDirtyFlag>) -> StoredAudioMetadata {
        var result = self
        let infoContainer = TagContainer.info(for: fileType)

        if dirtyFlags.contains(.tags) {
            for key in TagKey.allCases {
                let pending = description.tagProperties.tags[key]
                let saved = tags.tags[key] ?? (infoContainer == nil ? nil : info.tags[key]) ?? appleLoop.tags[key]
                guard pending != saved else { continue }

                result.tags.tags[key] = pending
                if infoContainer?.hasInfoField(for: key) == true { result.info.tags[key] = pending }
            }

            if fileType == .caf {
                result.iXML = mergedIXML(of: description)
            } else {
                result.bext = description.bextDescription
                result.iXML = description.iXMLMetadata
            }
        }

        if let infoContainer, let mirror = description.riffInfoFields?.tagsToMirror {
            for key in mirror where infoContainer.hasInfoField(for: key) {
                result.info.tags[key] = description.tagProperties.tags[key]
            }
        }

        if dirtyFlags.contains(.xmp) {
            result.xmpPacket = description.xmpMetadata.flatMap { $0.isEmpty ? nil : $0 }
        }

        return result
    }

    /// The iXML of a CAF whose save merges `description`'s BEXT into it.
    private func mergedIXML(of description: MetaAudioFileDescription) -> String? {
        do {
            let stored = try iXML.map { try IXMLMetadata(xml: $0) }.flatMap(BEXTDescription.init(ixmlMetadata:))
            return try IXMLMetadata.merging(description.bextDescription, stored: stored, into: description.iXMLMetadata)
        } catch {
            Log.error("BEXT not merged into the iXML of \(description.url.lastPathComponent):", error)
            return description.iXMLMetadata
        }
    }
}
