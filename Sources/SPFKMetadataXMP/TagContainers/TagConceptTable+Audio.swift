// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKAudioBase
import SPFKMetadataBase

extension TagConceptTable {
    /// An audio file's concepts. The XMP slots follow ``XMPMirroredField``'s table for the format, so
    /// a value written into one lands in the concept's native slot too, never another concept's.
    public static func audio(for fileType: AudioFileType?) -> TagConceptTable {
        fileType == .mp3 || fileType == .caf ? mp3 : wave
    }

    private static let dc = "http://purl.org/dc/elements/1.1/"
    private static let dm = "http://ns.adobe.com/xmp/1.0/DynamicMedia/"
    private static let bwf = "http://ns.adobe.com/bwf/bext/1.0/"
    private static let riffInfo = "http://ns.adobe.com/riff/info/"

    /// Sound libraries keep FX Name in `dc:title`, Notes in `xmpDM:logComment` and Category Full in
    /// `xmpDM:genre`, where the toolkit maps the last two to the comment and genre.
    private static let wave = TagConceptTable(
        concepts: shared(
            title: [.xmp(riffInfo, "riffinfo:name")],
            description: [],
            genre: []
        ) + [
            TagConcept("fxName", [.user("FXNAME"), .xmp(dc, "dc:title")]),
        ],
        contested: [
            TagContestedSlot(.xmp(dm, "xmpDM:logComment"), readings: [
                .adobe: TagSlot.native(.comment),
                .soundminer: [.user("NOTES")],
            ]),
            TagContestedSlot(.xmp(dm, "xmpDM:genre"), readings: [
                .adobe: TagSlot.native(.genre),
                .soundminer: [.user("CATEGORYFULL")],
            ]),
        ]
    )

    /// The toolkit's MP3 handler maps `dc:title`, `xmpDM:logComment` and `xmpDM:genre` to the
    /// title, comment and genre frames. A CAF, which it does not handle, is mapped as an MP3 is.
    private static let mp3 = TagConceptTable(concepts: shared(
        title: [.xmp(dc, "dc:title")],
        description: [.xmp(dm, "xmpDM:logComment")],
        genre: [.xmp(dm, "xmpDM:genre")]
    ))

    private static func shared(title: [TagSlot], description: [TagSlot], genre: [TagSlot]) -> [TagConcept] {
        [
            TagConcept("title", TagSlot.native(.title) + [.user("TRACKTITLE"), .aswg("songTitle")] + title),
            TagConcept("description", TagSlot.native(.comment) + [
                TagSlot(.bext, .bext(.description)), .user("DESCRIPTION"),
                TagSlot(.iXMLBEXT, .iXML("bext.BWF_DESCRIPTION")),
                .xmp(dc, "dc:description"), .xmp(bwf, "bext:description"),
            ] + description),
            TagConcept("keywords", TagSlot.native(.keywords) + [.user("KEYWORDS"), .xmp(dc, "dc:subject")], isList: true),
            TagConcept("artist", TagSlot.native(.artist) + [.user("ARTIST"), .xmp(dm, "xmpDM:artist")]),
            TagConcept("album", TagSlot.native(.album) + [.user("CDTITLE"), .xmp(dm, "xmpDM:album")]),
            TagConcept("library", [.user("LIBRARY"), .aswg("library")]),
            TagConcept("publisher", TagSlot.native(.label) + [.user("PUBLISHER"), .aswg("musicPublisher")]),
            TagConcept("composer", TagSlot.native(.composer) + [.user("COMPOSER"), .aswg("composer"), .xmp(dm, "xmpDM:composer")]),
            TagConcept("copyright", TagSlot.native(.copyright) + [.xmp(dc, "dc:rights")], renderingContainers: [.id3, .riffInfo, .cafInfo]),
            TagConcept("genre", TagSlot.native(.genre) + genre),
            TagConcept("timeSignature", TagSlot.native(.timeSignature) + [TagSlot(.xmp, .xmp(TagSlot.timeSignature))]),
            TagConcept("category", TagSlot.native(.ucsCategory) + [.user("CATEGORY"), .aswg("category")]),
            TagConcept("subcategory", TagSlot.native(.ucsSubcategory) + [.user("SUBCATEGORY"), .aswg("subCategory")]),
            TagConcept("catID", TagSlot.native(.ucsCatID) + [.user("CATID"), .aswg("catId")]),
            TagConcept("originator", TagSlot.bext(.originator, iXML: "BWF_ORIGINATOR") + [.xmp(bwf, "bext:originator")]),
            TagConcept("originationDate", TagSlot.bext(.originationDate, iXML: "BWF_ORIGINATION_DATE") + [.xmp(bwf, "bext:originationDate")]),
            TagConcept("codingHistory", TagSlot.bext(.codingHistory, iXML: "BWF_CODING_HISTORY") + [.xmp(bwf, "bext:codingHistory")]),
        ]
    }
}
