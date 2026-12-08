// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKAudioBase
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
    /// and iXML are the description's; under `.xmp`, so is the packet. INFO fields queued in
    /// ``RIFFInfoFields/tagsToMirror`` read as filled.
    public func overlaying(_ description: MetaAudioFileDescription, dirtyFlags: Set<MetadataDirtyFlag>) -> StoredAudioMetadata {
        var result = self
        let isWave = fileType == .wav

        if dirtyFlags.contains(.tags) {
            for key in TagKey.allCases {
                let pending = description.tagProperties.tags[key]
                let saved = tags.tags[key] ?? (isWave ? info.tags[key] : nil)
                guard pending != saved else { continue }

                result.tags.tags[key] = pending
                if isWave, key.infoFrame != nil { result.info.tags[key] = pending }
            }

            result.bext = description.bextDescription
            result.iXML = description.iXMLMetadata
        }

        if isWave, let mirror = description.riffInfoFields?.tagsToMirror {
            for key in mirror where key.infoFrame != nil {
                result.info.tags[key] = description.tagProperties.tags[key]
            }
        }

        if dirtyFlags.contains(.xmp) {
            result.xmpPacket = description.xmpMetadata.flatMap { $0.isEmpty ? nil : $0 }
        }

        return result
    }
}
