// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKMetadata
import SPFKUtils

/// Reads files' containers and compares them. Reads only; nothing is written.
public enum TagContainerCheck {
    /// `url`'s report over `containers`, from one read of its tag chunks; the audio is not read.
    public static func audio(url: URL, containers: Set<TagContainer>) throws -> TagContainerReport {
        try readAudio(url: url).report(containers: containers)
    }

    /// `url`'s tag chunks with `pending` laid over them, for comparing under any container choice.
    public static func readAudio(url: URL, pending: TagContainerPending? = nil) throws -> TagContainerRead {
        var stored = try StoredAudioMetadata(url: url)

        switch pending {
        case let .audio(description, dirtyFlags)?: stored = stored.overlaying(description, dirtyFlags: dirtyFlags)
        case nil: break
        }

        let table = TagConceptTable.audio(for: stored.fileType)
        return TagContainerRead(url: url, values: TagContainerValues(stored, table: table), table: table)
    }

    /// Each file's report in input order, or the error that kept it from being read.
    public static func audio(
        urls: [URL],
        containers: Set<TagContainer>,
        progress: (@Sendable (UnitInterval) async -> Void)? = nil
    ) async throws -> [Result<TagContainerReport, any Error>] {
        try await readAudio(urls: urls, progress: progress).map { result in
            result.map { $0.report(containers: containers) }
        }
    }

    /// Each file's read in input order, or the error that kept it from being read.
    public static func readAudio(
        urls: [URL],
        progress: (@Sendable (UnitInterval) async -> Void)? = nil
    ) async throws -> [Result<TagContainerRead, any Error>] {
        try await readAudio(sources: urls.map { TagContainerSource(url: $0) }, progress: progress)
    }

    /// Each source's read with its unsaved edits, in input order, or the error that kept it from
    /// being read.
    public static func readAudio(
        sources: [TagContainerSource],
        progress: (@Sendable (UnitInterval) async -> Void)? = nil
    ) async throws -> [Result<TagContainerRead, any Error>] {
        try await processBatch(
            count: sources.count,
            kind: .fileIO,
            name: { sources[$0].url.lastPathComponent },
            work: { index in
                try Task.checkCancellation()

                do {
                    return .success(try readAudio(url: sources[index].url, pending: sources[index].pending))
                } catch {
                    Log.error(sources[index].url.lastPathComponent, error)
                    return .failure(error)
                }
            },
            completed: { _, fraction in await progress?(fraction) }
        )
    }
}
