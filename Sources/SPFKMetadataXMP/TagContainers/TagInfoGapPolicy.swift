// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation

/// What a check does with a WAV's INFO field that is empty while its ID3 tag holds the value. A
/// save writes INFO only from tags that change, so such a gap survives every ordinary save.
public enum TagInfoGapPolicy: String, CaseIterable, Codable, Sendable {
    /// Reported as information, never filled.
    case reportOnly

    /// Reported as missing, and filled like any other container.
    case fill

    /// Neither reported nor filled.
    case ignore
}
