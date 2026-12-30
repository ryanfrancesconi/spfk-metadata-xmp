// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKMetadata
import SPFKMetadataBase
import SPFKMetadataXMP
import SPFKTesting
import Testing

/// A row's unsaved edits laid over its file's containers: what the check compares and the plan
/// writes from.
extension TagContainerCheckTests {
    private static let all = Set(TagContainer.allCases)

    private func read(_ url: URL, _ description: MetaAudioFileDescription, _ flags: Set<MetadataDirtyFlag>) throws -> TagContainerRead {
        try TagContainerCheck.readAudio(url: url, pending: .audio(description, dirtyFlags: flags))
    }

    @Test func aPendingTagEditIsReadInTagsAndINFO() async throws {
        let url = try await wave(Fixture(tags: [.comment: "Old"], bext: [.description: "Old"]))
        var description = try await MetaAudioFileDescription(parsing: url)
        description.set(tag: .comment, value: "New")

        let concept = try #require(try read(url, description, [.tags]).report(containers: Self.all).concept("description"))

        #expect(concept.state == .conflict)
        #expect(concept.values.first { $0.slot.container == .id3 }?.value == "New")
        #expect(concept.values.first { $0.slot.container == .riffInfo }?.value == "New")
        #expect(concept.values.first { $0.slot.container == .bext }?.value == "Old")
    }

    @Test func aCleanRowReadsTheFile() async throws {
        let url = try await wave(Fixture(tags: [.comment: "Old"], bext: [.description: "Old"]))
        var description = try await MetaAudioFileDescription(parsing: url)
        description.set(tag: .comment, value: "Not marked")

        let report = try read(url, description, []).report(containers: Self.all)
        #expect(report.concept("description")?.state == .agree)
    }

    @Test func aFillCarriesThePendingValueAndLeavesItInPlace() async throws {
        let url = try await wave(Fixture(tags: [.comment: "Old"], bext: [.originator: "Recorder"]))
        var description = try await MetaAudioFileDescription(parsing: url)
        description.set(tag: .comment, value: "New")

        let plan = TagSync.plan(try read(url, description, [.tags]), containers: Self.all, options: TagSyncOptions())
        let changes = plan.changes.filter { $0.concept == "description" }

        #expect(changes.map(\.slot) == [TagSlot(.bext, .bext(.description))])
        #expect(changes.first?.after == "New")
    }

    @Test func pendingBEXTAndIXMLComeFromTheDescription() async throws {
        let url = try await wave(Fixture(tags: [.title: "Rain", .comment: "Rain"], user: ["TRACKTITLE": "Rain"], bext: [.description: "Rain"]))
        var description = try await MetaAudioFileDescription(parsing: url)
        description.bextDescription?[.description] = "Thunder"
        var ixml = try IXMLMetadata(xml: try #require(description.iXMLMetadata))
        ixml.setValue("Storm", for: try #require(IXMLTagDescriptor.descriptor(forIdentifier: "user.TRACKTITLE")))
        description.iXMLMetadata = ixml.xml

        let report = try read(url, description, [.tags]).report(containers: Self.all)

        #expect(report.concept("description")?.values.first { $0.slot.container == .bext }?.value == "Thunder")
        #expect(report.concept("title")?.values.first { $0.slot.container == .iXMLUser }?.value == "Storm")
        #expect(report.concept("title")?.values.first { $0.slot.container == .id3 }?.value == "Rain")
    }

    /// A CAF's BEXT is saved into its iXML, so the pending iXML holds it.
    @Test func aCAFsPendingBEXTIsReadInItsIXML() async throws {
        let url = try await caf(Fixture(tags: [.title: "Rain"], bext: [.originator: "Recorder"]))
        var description = try await MetaAudioFileDescription(parsing: url)
        description.set(tag: .title, value: "Storm")
        description.bextDescription?[.originator] = "Editor"

        let values = try read(url, description, [.tags]).values
        #expect(values.values[TagSlot(.cafInfo, .tag(.title))] == "Storm")
        #expect(values.values[TagSlot(.iXMLBEXT, .iXML("bext.BWF_ORIGINATOR"))] == "Editor")
        #expect(!values.containers.contains(.bext))
    }

    /// A save leaves an Apple Loop's strings in their own chunk, so no container gains them.
    @Test func anAppleLoopsStringsAreNoPendingEdit() {
        var stored = StoredAudioMetadata(fileType: .caf)
        stored.tags.tags = [.title: "Rain"]
        stored.appleLoop = TagData(tags: [.genre: "Dubstep", .timeSignature: "4/4"])

        var description = MetaAudioFileDescription(url: URL(fileURLWithPath: "/loop.caf"), fileType: .caf)
        description.tagProperties.tags = [.title: "Storm", .genre: "Dubstep", .timeSignature: "6/8"]

        let pending = stored.overlaying(description, dirtyFlags: [.tags])
        #expect(pending.tags.tags == [.title: "Storm", .timeSignature: "6/8"])
        #expect(pending.info.tags == [.title: "Storm", .timeSignature: "6/8"])
    }

    @Test func aPendingPacketIsReadOnlyUnderTheXMPFlag() async throws {
        let url = try await wave(Fixture(user: ["FXNAME": "Rain"], packet: Self.packet(Self.alt("dc:title", "Rain"))))
        var description = try await MetaAudioFileDescription(parsing: url)
        description.xmpMetadata = Self.packet(Self.alt("dc:title", "Thunder"))

        let pending = try read(url, description, [.xmp]).report(containers: Self.all).concept("fxName")
        #expect(pending?.state == .conflict)
        #expect(pending?.values.first { $0.slot.container == .xmp }?.value == "Thunder")

        #expect(try read(url, description, [.tags]).report(containers: Self.all).concept("fxName")?.state == .agree)
    }

    @Test func aQueuedINFOFillReadsAsFilled() async throws {
        let url = try await wave(Fixture(tags: [.title: "Rain"], user: ["TRACKTITLE": "Rain"], info: [("IART", "Someone")]))
        var description = try await MetaAudioFileDescription(parsing: url)

        let gap = try read(url, description, []).report(containers: Self.all, infoGaps: .fill).concept("title")
        #expect(gap?.missing == [TagSlot(.riffInfo, .tag(.title))])

        var fields = description.riffInfoFields ?? RIFFInfoFields()
        fields.tagsToMirror = [.title]
        description.riffInfoFields = fields

        let concept = try read(url, description, [.tags]).report(containers: Self.all, infoGaps: .fill).concept("title")
        #expect(concept?.state == .agree)
        #expect(concept?.values.first { $0.slot.container == .riffInfo }?.value == "Rain")
    }
}
