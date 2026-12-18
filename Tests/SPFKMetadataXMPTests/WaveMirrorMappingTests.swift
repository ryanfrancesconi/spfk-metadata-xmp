// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKBaseTesting
import SPFKMetadata
import SPFKMetadataBase
import SPFKMetadataXMP
import SPFKTesting
import Testing

/// Sound-library WAVs (Soundminer, BaseHead) keep FX Name in `dc:title`, Notes in
/// `xmpDM:logComment` and Category Full in `xmpDM:genre`, each distinct from the native title,
/// comment and genre. An XMP edit must not overwrite those native fields, and the pane must show
/// the packet's values rather than the native ones.
@Suite
class WaveMirrorMappingTests: BinTestCase {
    private static let dc = "http://purl.org/dc/elements/1.1/"
    private static let dm = "http://ns.adobe.com/xmp/1.0/DynamicMedia/"

    private static func packet(_ body: String) -> String {
        """
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
        <rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:xmpDM="http://ns.adobe.com/xmp/1.0/DynamicMedia/">
        \(body)
        </rdf:Description></rdf:RDF></x:xmpmeta>
        """
    }

    private static let libraryPacket = packet("""
    <xmpDM:logComment>Notes</xmpDM:logComment><xmpDM:genre>CategoryFull</xmpDM:genre>
    <dc:title><rdf:Alt><rdf:li xml:lang="x-default">FXName</rdf:li></rdf:Alt></dc:title>
    """)

    private static let packetReads = [
        XMPPropertyRead(namespace: dm, name: "logComment"),
        XMPPropertyRead(namespace: dm, name: "genre"),
        XMPPropertyRead(namespace: dc, name: "title"),
    ]

    /// The edit the pane sends: its packet with `body`'s properties set over it.
    private func edit(_ url: URL, setting body: String) throws -> XMPEdit {
        let baseline = try storedPacketIfPresent(at: url)
        let edited = try #require(try XMP.merging(changesFrom: nil, to: Self.packet(body), onto: baseline))
        return XMPEdit(baseline: baseline, edited: edited)
    }

    /// A WAV whose native title, comment, genre and iXML hold the library's distinct values, with
    /// no XMP packet unless `packet` is given.
    private func libraryShapedWave(packet: String? = nil) async throws -> URL {
        let url = try copyToBin(url: TestBundleResources.shared.ixml_chunk)
        var description = try await MetaAudioFileDescription(parsing: url)
        description.set(tag: .title, value: "TrackTitle")
        description.set(tag: .comment, value: "Description")
        description.set(tag: .genre, value: "Category")

        var ixml = try description.iXMLMetadata.map { try IXMLMetadata(xml: $0) } ?? IXMLMetadata()
        ixml.note = "iXML Note"
        var user = ixml.userFields ?? IXMLUserFields()
        user.fxName = "FXName"
        ixml.setUserFields(user)
        description.iXMLMetadata = ixml.xml

        try description.save(dirtyFlags: [.tags], storedXMPPacket: packet.map { .replace($0) } ?? .keep)
        return url
    }

    // MARK: - Mirror

    @Test func aTitleEditLandsInTheIXMLFXName() async throws {
        let url = try await libraryShapedWave()
        let title = "<dc:title><rdf:Alt><rdf:li xml:lang=\"x-default\">Edited FX</rdf:li></rdf:Alt></dc:title>"

        var description = try await MetaAudioFileDescription(parsing: url)
        try description.save(dirtyFlags: [], xmpEdit: try edit(url, setting: title))

        let saved = try await MetaAudioFileDescription(parsing: url)
        let ixml = try IXMLMetadata(xml: try #require(saved.iXMLMetadata))
        #expect(ixml.userFields?.fxName == "Edited FX")
        #expect(saved.tagProperties.tags[.title] == "TrackTitle")
    }

    @Test func aLogCommentEditStaysInThePacket() async throws {
        let url = try await libraryShapedWave(packet: Self.libraryPacket)

        var description = try await MetaAudioFileDescription(parsing: url)
        try description.save(dirtyFlags: [], xmpEdit: try edit(url, setting: "<xmpDM:logComment>Edited Notes</xmpDM:logComment>"))

        let saved = try await MetaAudioFileDescription(parsing: url)
        #expect(saved.tagProperties.tags[.comment] == "Description")
        #expect(try IXMLMetadata(xml: try #require(saved.iXMLMetadata)).note == "iXML Note")

        let shown = try XMP.getProperties(Self.packetReads, inPacket: try XMP.parseStored(url: url))
        #expect(shown[0] == ["Edited Notes"])
        #expect(shown[1] == ["CategoryFull"])
    }

    @Test func aGenreEditStaysInThePacket() async throws {
        let url = try await libraryShapedWave(packet: Self.libraryPacket)

        var description = try await MetaAudioFileDescription(parsing: url)
        try description.save(dirtyFlags: [], xmpEdit: try edit(url, setting: "<xmpDM:genre>Edited Full</xmpDM:genre>"))

        let saved = try await MetaAudioFileDescription(parsing: url)
        #expect(saved.tagProperties.tags[.genre] == "Category")

        let shown = try XMP.getProperties(Self.packetReads, inPacket: try XMP.parseStored(url: url))
        #expect(shown[0] == ["Notes"])
        #expect(shown[1] == ["Edited Full"])
    }

    /// The pane shows the toolkit's packet for a file without one, so a save writes that packet
    /// with the edit rather than the edited property alone.
    @Test func aFirstEditKeepsThePacketThePaneShowed() async throws {
        let url = try await libraryShapedWave()
        let shownBefore = try #require(try storedPacketIfPresent(at: url))
        let before = try XMP.getProperties(Self.packetReads, inPacket: shownBefore)

        var description = try await MetaAudioFileDescription(parsing: url)
        try description.save(dirtyFlags: [], xmpEdit: try edit(url, setting: "<xmpDM:scene>XMP Scene</xmpDM:scene>"))

        let stored = try #require(StoredXMPPacketWrite.storedPacket(in: url))
        let after = try XMP.getProperties(Self.packetReads, inPacket: stored)
        #expect(after == before)
        #expect(try XMP.getProperties([XMPPropertyRead(namespace: Self.dm, name: "scene")], inPacket: stored)[0] == ["XMP Scene"])
    }

    // MARK: - Pane read

    @Test func aWaveWithAPacketReadsThePacketsOwnValues() async throws {
        let url = try await libraryShapedWave(packet: Self.libraryPacket)

        let stored = try XMP.getProperties(Self.packetReads, inPacket: try XMP.parseStored(url: url))
        #expect(stored == [["Notes"], ["CategoryFull"], ["FXName"]])

        // The toolkit's read imports ICMT and IGNR over the packet.
        let toolkit = try XMP.getProperties(Self.packetReads, inPacket: try XMP.parse(url: url))
        #expect(toolkit[0] == ["Description"])
        #expect(toolkit[1] == ["Category"])
    }

    @Test(arguments: ["mp3_id3", "tabla_mp3", "wav", "tabla_aif", "tabla_m4a"])
    func aFileWithoutAStoredPacketReadsAsTheToolkitDoes(_ name: String) async throws {
        let shared = TestBundleResources.shared
        let url: URL = switch name {
        case "mp3_id3": try copyToBin(url: shared.mp3_id3)
        case "tabla_mp3": try copyToBin(url: shared.tabla_mp3)
        case "tabla_aif": try copyToBin(url: shared.tabla_aif)
        case "tabla_m4a": try copyToBin(url: shared.tabla_m4a)
        default: try await libraryShapedWave()
        }

        #expect(try storedPacketIfPresent(at: url) == (try packetIfPresent(at: url)))
    }
}
