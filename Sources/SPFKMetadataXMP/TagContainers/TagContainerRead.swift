// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation

/// One file's containers as read, compared again under any container choice without a re-read.
public struct TagContainerRead: Sendable {
    public let url: URL
    public let values: TagContainerValues
    public let table: TagConceptTable

    public init(url: URL, values: TagContainerValues, table: TagConceptTable) {
        self.url = url
        self.values = values
        self.table = table
    }

    public func report(containers: Set<TagContainer>, infoGaps: TagInfoGapPolicy = .reportOnly) -> TagContainerReport {
        TagContainerReport(url: url, values: values, table: table, containers: containers, infoGaps: infoGaps)
    }
}
