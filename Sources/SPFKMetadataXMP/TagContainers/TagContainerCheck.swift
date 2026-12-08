// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKMetadata
import SPFKUtils

/// Reads files' containers and compares them. Reads only; nothing is written.
public enum TagContainerCheck {
    /// `url`'s report over `containers`, from one read of its tag chunks; the audio is not read.
    public static func audio(url: URL, containers: Set<TagContainer>) throws -> TagContainerReport {
        let stored = try StoredAudioMetadata(url: url)
        let table = TagConceptTable.audio(for: stored.fileType)
        let values = TagContainerValues(stored, table: table)
        return TagContainerReport(url: url, values: values, table: table, containers: containers)
    }

    /// Each file's report in input order, or the error that kept it from being read.
    public static func audio(
        urls: [URL],
        containers: Set<TagContainer>,
        progress: (@Sendable (UnitInterval) async -> Void)? = nil
    ) async throws -> [Result<TagContainerReport, any Error>] {
        try await processBatch(
            count: urls.count,
            kind: .fileIO,
            name: { urls[$0].lastPathComponent },
            work: { index in
                try Task.checkCancellation()

                do {
                    return .success(try audio(url: urls[index], containers: containers))
                } catch {
                    Log.error(urls[index].lastPathComponent, error)
                    return .failure(error)
                }
            },
            completed: { _, fraction in await progress?(fraction) }
        )
    }
}
