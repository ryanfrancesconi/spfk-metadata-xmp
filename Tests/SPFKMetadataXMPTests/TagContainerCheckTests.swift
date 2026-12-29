// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKBaseTesting
import SPFKMetadata
import SPFKMetadataBase
import SPFKMetadataXMP
import SPFKTesting
import Testing

/// Each drift case measured on real sound libraries, rebuilt on a fixture copy and checked.
@Suite
class TagContainerCheckTests: BinTestCase {
    struct Fixture {
        var tags: [TagKey: String] = [:]
        var user: [String: String] = [:]
        var aswg: [String: String] = [:]
        var bext: [BEXTDescription.Key: String]?
        var iXMLOriginationDate: String?
        var packet: String?

        /// Replaces the INFO list after the save, which writes INFO from the same tags as ID3.
        var info: [(String, String)]?
    }

    static func packet(_ body: String) -> String {
        """
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
        <rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:xmpDM="http://ns.adobe.com/xmp/1.0/DynamicMedia/" xmlns:riffinfo="http://ns.adobe.com/riff/info/">
        \(body)
        </rdf:Description></rdf:RDF></x:xmpmeta>
        """
    }

    static func alt(_ name: String, _ value: String) -> String {
        "<\(name)><rdf:Alt><rdf:li xml:lang=\"x-default\">\(value)</rdf:li></rdf:Alt></\(name)>"
    }

    func wave(_ fixture: Fixture) async throws -> URL {
        let url = try copyToBin(url: TestBundleResources.shared.tabla_wav)
        try await write(fixture, to: url)
        return url
    }

    func caf(_ fixture: Fixture) async throws -> URL {
        let url = try copyToBin(url: TestBundleResources.shared.tabla_caf)
        try await write(fixture, to: url)
        return url
    }

    func write(_ fixture: Fixture, to url: URL) async throws {
        var description = try await MetaAudioFileDescription(parsing: url)
        description.tagProperties.data = TagData()
        for (key, value) in fixture.tags { description.set(tag: key, value: value) }

        if let fields = fixture.bext {
            var bext = BEXTDescription()
            for (key, value) in fields { bext[key] = value }
            description.bextDescription = bext
        }

        if fixture.user.isNotEmpty || fixture.aswg.isNotEmpty || fixture.iXMLOriginationDate != nil {
            var ixml = IXMLMetadata()
            for (tag, value) in fixture.user { ixml.setValue(value, for: try #require(IXMLTagDescriptor.descriptor(forIdentifier: "user.\(tag)"))) }
            for (tag, value) in fixture.aswg { ixml.setValue(value, for: try #require(IXMLTagDescriptor.descriptor(forIdentifier: "aswg.\(tag)"))) }
            ixml.bextOriginationDate = fixture.iXMLOriginationDate
            description.iXMLMetadata = ixml.xml
        }

        try description.save(dirtyFlags: [.tags], storedXMPPacket: fixture.packet.map { .replace($0) } ?? .keep)

        if let info = fixture.info { try Self.replaceINFO(in: url, with: info) }
    }

    func check(_ url: URL, _ containers: Set<TagContainer> = Set(TagContainer.allCases)) throws -> TagContainerReport {
        try TagContainerCheck.audio(url: url, containers: containers)
    }

    /// Drops the file's `LIST`/`INFO` chunk and appends one holding `items`.
    static func replaceINFO(in url: URL, with items: [(String, String)]) throws {
        var data = try Data(contentsOf: url)
        var output = Data(data[0 ..< 12])
        var offset = 12

        while offset + 8 <= data.count {
            let id = String(decoding: data[offset ..< offset + 4], as: UTF8.self)
            let size = Int(data[offset + 4 ..< offset + 8].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
            let end = min(data.count, offset + 8 + size + (size & 1))
            let isINFO = id == "LIST" && String(decoding: data[offset + 8 ..< offset + 12], as: UTF8.self) == "INFO"
            if !isINFO { output.append(data[offset ..< end]) }
            offset = end
        }

        var list = Data("INFO".utf8)
        for (id, value) in items {
            var text = Data(value.utf8)
            text.append(0)
            list.append(contentsOf: Array(id.utf8))
            withUnsafeBytes(of: UInt32(text.count).littleEndian) { list.append(contentsOf: $0) }
            list.append(text)
            if text.count & 1 == 1 { list.append(0) }
        }

        output.append(contentsOf: Array("LIST".utf8))
        withUnsafeBytes(of: UInt32(list.count).littleEndian) { output.append(contentsOf: $0) }
        output.append(list)

        let riffSize = UInt32(output.count - 8).littleEndian
        withUnsafeBytes(of: riffSize) { output.replaceSubrange(4 ..< 8, with: $0) }
        data = output
        try data.write(to: url)
    }

    // MARK: - Library cases

    @Test func fxNameInTheTitlePropertyAgreesWithTheIXMLFXName() async throws {
        let url = try await wave(Fixture(
            tags: [.title: "TrackTitle", .comment: "Description", .genre: "Category"],
            user: ["TRACKTITLE": "TrackTitle", "FXNAME": "FXName", "NOTES": "Notes", "CATEGORYFULL": "CategoryFull"],
            packet: Self.packet(
                Self.alt("dc:title", "FXName") + "<riffinfo:name>TrackTitle</riffinfo:name>"
                    + "<xmpDM:logComment>Notes</xmpDM:logComment><xmpDM:genre>CategoryFull</xmpDM:genre>"
            )
        ))

        let report = try check(url)
        #expect(report.concept("title")?.state == .agree)
        #expect(report.concept("fxName")?.state == .agree)
        #expect(report.concept("title")?.values.map(\.slot.container) == [.id3, .riffInfo, .iXMLUser, .xmp])

        #expect(report.contested.count == 2)
        #expect(report.contested.allSatisfy { $0.follows == [.soundminer] })
    }

    @Test func aLogCommentHoldingTheCommentFollowsAdobe() async throws {
        let url = try await wave(Fixture(
            tags: [.comment: "Description", .genre: "Category"],
            user: ["NOTES": "Notes"],
            packet: Self.packet("<xmpDM:logComment>Description</xmpDM:logComment><xmpDM:genre>Something Else</xmpDM:genre>")
        ))

        let report = try check(url)
        let logComment = try #require(report.contested.first { $0.value == "Description" })
        #expect(logComment.follows == [.adobe])

        let genre = try #require(report.contested.first { $0.value == "Something Else" })
        #expect(genre.follows.isEmpty)
    }

    @Test func aFilenameInTheTrackTitleConflicts() async throws {
        let url = try await wave(Fixture(
            tags: [.title: "Impact Spray"],
            user: ["TRACKTITLE": "CEDS WATER Impact Spray Large.wav"]
        ))

        let title = try #require(try check(url).concept("title"))
        #expect(title.state == .conflict)
        #expect(Set(title.values.map(\.value)) == ["Impact Spray", "CEDS WATER Impact Spray Large.wav"])
    }

    @Test func aStaleCatIDConflictsWithASWG() async throws {
        let url = try await wave(Fixture(
            tags: [.ucsCatID: "DSGNImpt"],
            user: ["CATID": "DSGNImpt"],
            aswg: ["catId": "DSGNStngr"]
        ))

        let catID = try #require(try check(url).concept("catID"))
        #expect(catID.state == .conflict)
        #expect(catID.values.first { $0.slot.container == .iXMLASWG }?.value == "DSGNStngr")
    }

    @Test func copyrightRenderedTwoWaysIsNotAConflict() async throws {
        let id3 = "2019 Pro Sound Effects-The Odyssey Collection: Foley"
        let info = "2019 Pro Sound Effects (The Odyssey Collection: Foley) http://www.prosoundeffects.com"
        let url = try await wave(Fixture(tags: [.copyright: id3], info: [("ICOP", info)]))

        #expect(try check(url).concept("copyright")?.state == .rendered)

        try await write(Fixture(tags: [.copyright: id3], packet: Self.packet(Self.alt("dc:rights", "Someone Else")), info: [("ICOP", info)]), to: url)
        #expect(try check(url).concept("copyright")?.state == .conflict)

        try await write(Fixture(tags: [.copyright: id3], packet: Self.packet(Self.alt("dc:rights", id3)), info: [("ICOP", info)]), to: url)
        #expect(try check(url).concept("copyright")?.state == .rendered)
    }

    @Test func theBEXTDateConflictsWithTheIXMLBEXTSection() async throws {
        let url = try await wave(Fixture(
            bext: [.originationDate: "2022-01-17", .description: "Low punch"],
            iXMLOriginationDate: "2021-11-03"
        ))

        let date = try #require(try check(url).concept("originationDate"))
        #expect(date.state == .conflict)
        #expect(Set(date.values.map(\.slot.container)) == [.bext, .iXMLBEXT])
    }

    @Test func infoAndID3AreReadApart() async throws {
        let url = try await wave(Fixture(tags: [.title: "ID3 Title"], info: [("INAM", "INFO Title")]))

        let title = try #require(try check(url).concept("title"))
        #expect(title.state == .conflict)
        #expect(title.values.first { $0.slot.container == .id3 }?.value == "ID3 Title")
        #expect(title.values.first { $0.slot.container == .riffInfo }?.value == "INFO Title")
    }

    // MARK: - States

    @Test func keywordsOnlyInIXMLAreMissingFromTheTags() async throws {
        let url = try await wave(Fixture(tags: [.title: "Rain"], user: ["KEYWORDS": "rain; thunder"]))

        let keywords = try #require(try check(url).concept("keywords"))
        #expect(keywords.state == .missing(in: [TagSlot(.id3, .tag(.keywords)), TagSlot(.riffInfo, .tag(.keywords))]))
    }

    @Test func keywordListsCompareAsSets() async throws {
        let url = try await wave(Fixture(tags: [.keywords: "Rain, Thunder"], user: ["KEYWORDS": "thunder; rain"]))
        #expect(try check(url).concept("keywords")?.state == .agree)
    }

    @Test func caseAndPunctuationDifferencesAreSoft() async throws {
        let url = try await wave(Fixture(tags: [.artist: "boom library"], user: ["ARTIST": "BOOM Library."]))
        #expect(try check(url).concept("artist")?.state == .soft)
    }

    // MARK: - Container choice

    @Test func onlyTheChosenContainersAreCompared() async throws {
        let url = try await wave(Fixture(
            tags: [.comment: "Low punch", .keywords: "punch", .title: "Punch"],
            user: ["KEYWORDS": "kick", "DESCRIPTION": "Other"],
            bext: [.description: "Low punch"],
            packet: Self.packet("<xmpDM:logComment>Notes</xmpDM:logComment>")
        ))

        let report = try check(url, [.id3, .riffInfo, .bext])
        #expect(report.containers == [.id3, .riffInfo, .bext])
        #expect(report.concept("keywords") == nil)
        #expect(report.concept("title") == nil)
        #expect(report.contested.isEmpty)

        let description = try #require(report.concept("description"))
        #expect(description.state == .agree)
        #expect(Set(description.values.map(\.slot.container)) == [.id3, .riffInfo, .bext])

        // One container leaves nothing to compare.
        #expect(try check(url, [.bext]).concepts.isEmpty)
    }

    @Test func oneReadComparesUnderEachChoiceAsAFreshCheckDoes() async throws {
        let url = try await wave(Fixture(
            tags: [.comment: "Low punch", .keywords: "punch"],
            user: ["KEYWORDS": "kick"],
            bext: [.description: "Low"]
        ))

        let read = try TagContainerCheck.readAudio(url: url)

        for containers: Set<TagContainer> in [[.id3, .riffInfo, .bext], [.id3, .iXMLUser], Set(TagContainer.allCases)] {
            let reread = read.report(containers: containers)
            let fresh = try check(url, containers)
            #expect(reread.concepts == fresh.concepts)
            #expect(reread.containers == fresh.containers)
        }
    }

    @Test func aWaveWithoutAStoredPacketHasNoXMPContainer() async throws {
        let url = try await wave(Fixture(tags: [.title: "Rain"], user: ["FXNAME": "Rain FX"]))

        // The toolkit builds a packet from the native tags for such a file.
        #expect(try packetIfPresent(at: url) != nil)

        let report = try check(url)
        #expect(!report.containers.contains(.xmp))
        #expect(report.concept("fxName") == nil)
    }

    @Test func anMP3TitleComparesWithItsTitleProperty() async throws {
        let url = try copyToBin(url: TestBundleResources.shared.tabla_mp3)
        var description = try await MetaAudioFileDescription(parsing: url)
        description.tagProperties.data = TagData()
        description.set(tag: .title, value: "Song")
        try description.save(dirtyFlags: [.tags], storedXMPPacket: .replace(Self.packet(Self.alt("dc:title", "Other"))))

        let report = try check(url)
        #expect(report.containers == [.id3, .xmp])
        #expect(report.concept("title")?.state == .conflict)
        #expect(report.concept("fxName") == nil)
        #expect(report.contested.isEmpty)
    }

    @Test func aBatchKeepsInputOrderAndReportsUnreadableFiles() async throws {
        let url = try await wave(Fixture(tags: [.title: "Rain"], user: ["TRACKTITLE": "Rain"]))
        let missing = bin.appendingPathComponent("missing.wav")

        let results = try await TagContainerCheck.audio(urls: [url, missing, url], containers: Set(TagContainer.allCases))
        #expect(results.count == 3)
        #expect(try results[0].get().concept("title")?.state == .agree)
        #expect(try results[2].get().url == url)

        guard case .failure = results[1] else {
            Issue.record("a missing file read as \(results[1])")
            return
        }
    }
}

extension TagContainerReport {
    func concept(_ id: String) -> TagConceptReport? {
        concepts.first { $0.concept.id == id }
    }
}
