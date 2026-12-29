// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKAudioBase
import SPFKMetadataBase

/// One place in a file that can hold a copy of a tag value. iXML's USER, ASWG and BEXT sections
/// count as separate containers, as each is present or absent on its own.
public enum TagContainer: String, CaseIterable, Codable, Sendable {
    case id3
    case riffInfo

    /// A CAF's `info` strings.
    case cafInfo

    case vorbis
    case mp4
    case bext
    case iXMLUser
    case iXMLASWG
    case iXMLBEXT
    case xmp

    /// The container holding an audio format's own tags: ID3 on WAV, CAF, MP3, AIFF and AAC, Vorbis
    /// comments on FLAC, Ogg and Opus, atoms on MPEG-4. Nil for a format with none of these.
    public static func nativeTags(for fileType: AudioFileType?) -> TagContainer? {
        switch fileType {
        case .wav, .caf, .mp3, .aiff, .aifc, .aac: .id3
        case .flac, .ogg, .opus: .vorbis
        case .m4a, .mp4: .mp4
        default: nil
        }
    }

    /// The container a save writes beside the ID3 tag, from the same tags.
    static func info(for fileType: AudioFileType?) -> TagContainer? {
        switch fileType {
        case .wav: .riffInfo
        case .caf: .cafInfo
        default: nil
        }
    }

    var isInfo: Bool {
        self == .riffInfo || self == .cafInfo
    }

    /// Whether this INFO container has a field for `key`.
    func hasInfoField(for key: TagKey) -> Bool {
        switch self {
        case .riffInfo: key.infoFrame != nil
        case .cafInfo: CAFInfoKey.allCases.contains { $0.tagKey == key }
        default: false
        }
    }
}
