// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation

/// The text form of an XMP date: the ISO 8601 profile the toolkit's `ConvertToDate` reads,
/// `YYYY`, `YYYY-MM`, `YYYY-MM-DD`, or `YYYY-MM-DDThh:mm` with optional seconds, fraction and
/// time zone.
public enum XMPDate {
    /// The forms, for a reply refusing a value.
    public static let form = "an XMP date: YYYY, YYYY-MM, YYYY-MM-DD, or YYYY-MM-DDThh:mm with optional :ss, .s and a zone (Z or +hh:mm/-hh:mm), e.g. 2026-07-13T20:16:10-07:00"

    public static func isValid(_ text: String) -> Bool {
        guard let match = text.wholeMatch(of: pattern) else { return false }

        let output = match.output
        let year = Int(output.1) ?? 0
        let month = output.2.flatMap { Int($0) }
        let day = output.3.flatMap { Int($0) }

        if let month, !(1 ... 12).contains(month) { return false }

        if let month, let day {
            let components = DateComponents(calendar: Calendar(identifier: .gregorian), year: year, month: month, day: day)
            guard components.isValidDate else { return false }
        }

        if let hour = output.4.flatMap({ Int($0) }), hour > 23 { return false }
        if let minute = output.5.flatMap({ Int($0) }), minute > 59 { return false }
        if let second = output.6.flatMap({ Int($0) }), second > 59 { return false }
        if let zoneHour = output.7.flatMap({ Int($0) }), zoneHour > 23 { return false }
        if let zoneMinute = output.8.flatMap({ Int($0) }), zoneMinute > 59 { return false }

        return true
    }

    // A regex is not Sendable, so it is built per call rather than stored.
    private static var pattern: Regex<(Substring, Substring, Substring?, Substring?, Substring?, Substring?, Substring?, Substring?, Substring?)> {
        /(\d{4})(?:-(\d{2})(?:-(\d{2})(?:T(\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?(?:Z|[+-](\d{2}):(\d{2}))?)?)?)?/
    }
}
