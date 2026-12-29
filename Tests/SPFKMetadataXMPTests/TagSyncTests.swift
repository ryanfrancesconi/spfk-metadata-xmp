// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKMetadata
import SPFKMetadataBase
import SPFKMetadataXMP
import SPFKTesting
import Testing

/// Alignment plans from a check, and their writes saved and read back from disk.
extension TagContainerCheckTests {
    private static let all = Set(TagContainer.allCases)

    private func plan(
        _ url: URL,
        _ options: TagSyncOptions = TagSyncOptions(),
        containers: Set<TagContainer> = all,
        resolutions: [String: TagContainer] = [:]
    ) throws -> TagSyncPlan {
        TagSync.plan(try TagContainerCheck.readAudio(url: url), containers: containers, options: options, resolutions: resolutions)
    }

    /// `plan` written into the file's description and saved, as a row's pending edits are.
    @discardableResult
    private func save(_ plan: TagSyncPlan, to url: URL) async throws -> MetaAudioFileDescription {
        var description = try await MetaAudioFileDescription(parsing: url)
        let flags = description.apply(plan.changes)
        let xmp = plan.changes.filter { $0.slot.container == .xmp }

        let packet: StoredXMPPacketWrite = xmp.isEmpty ? .keep : .replace(try XMP.applying(changes: xmp, toPacket: XMP.parseStored(url: url)))
        try description.save(dirtyFlags: flags, storedXMPPacket: packet)
        return description
    }

    // MARK: - Fill

    @Test func aFillCopiesTheAgreedValueIntoEveryEmptySlot() async throws {
        let url = try await wave(Fixture(tags: [.title: "Rain"], user: ["KEYWORDS": "rain; thunder"]))

        let plan = try plan(url)
        let title = plan.changes.filter { $0.concept == "title" }
        #expect(title.map(\.slot) == [TagSlot(.iXMLUser, .iXML("user.TRACKTITLE"))])
        #expect(title.allSatisfy { $0.kind == .fill && $0.before == nil && $0.after == "Rain" })

        try await save(plan, to: url)

        let report = try check(url)
        #expect(report.concept("title")?.state == .agree)
        #expect(report.concept("keywords")?.state == .agree)
        #expect(report.concept("keywords")?.values.map(\.slot.container) == [.id3, .riffInfo, .iXMLUser])
    }

    @Test func fillOffWritesNothing() async throws {
        let url = try await wave(Fixture(tags: [.title: "Rain"], user: ["KEYWORDS": "rain"]))
        #expect(try plan(url, TagSyncOptions(fillMissing: false)).isEmpty)
    }

    @Test func onlyTheChosenContainersAreFilled() async throws {
        let url = try await wave(Fixture(tags: [.comment: "Low punch"], user: ["TRACKTITLE": "Punch"], bext: [.originator: "Recorder"]))

        let plan = try plan(url, containers: [.id3, .riffInfo, .bext])
        #expect(plan.changes.map(\.slot) == [TagSlot(.bext, .bext(.description))])
    }

    // MARK: - Conflicts

    @Test func aConflictIsKeptUntilAContainerIsChosen() async throws {
        let url = try await wave(Fixture(tags: [.ucsCatID: "DSGNImpt"], user: ["CATID": "DSGNImpt"], aswg: ["catId": "DSGNStngr"]))

        #expect(try plan(url).changes.filter { $0.concept == "catID" }.isEmpty)

        let resolved = try plan(url, resolutions: ["catID": .iXMLASWG])
        let changes = resolved.changes.filter { $0.concept == "catID" }
        #expect(Set(changes.map(\.slot.container)) == [.id3, .iXMLUser])
        #expect(changes.allSatisfy { $0.kind == .resolve && $0.after == "DSGNStngr" })
        #expect(changes.first { $0.slot.container == .iXMLUser }?.before == "DSGNImpt")

        try await save(resolved, to: url)
        #expect(try check(url).concept("catID")?.state == .agree)
    }

    @Test func resolvingByOrderTakesTheFirstContainerHoldingAValue() async throws {
        let url = try await wave(Fixture(tags: [.title: "Impact Spray"], user: ["TRACKTITLE": "CEDS WATER Impact Spray Large.wav"]))

        let byOrder = try plan(url, TagSyncOptions(resolutionOrder: TagSyncOptions.defaultResolutionOrder))
        #expect(byOrder.changes.filter { $0.concept == "title" }.map(\.after) == ["Impact Spray"])

        // A choice made for the file wins over the order.
        let chosen = try plan(url, TagSyncOptions(resolutionOrder: TagSyncOptions.defaultResolutionOrder), resolutions: ["title": .iXMLUser])
        #expect(Set(chosen.changes.filter { $0.concept == "title" }.map(\.after)) == ["CEDS WATER Impact Spray Large.wav"])
    }

    @Test func aRenderedDifferenceIsNeverResolved() async throws {
        let id3 = "2019 Pro Sound Effects-The Odyssey Collection: Foley"
        let info = "2019 Pro Sound Effects (The Odyssey Collection: Foley) http://www.prosoundeffects.com"
        let url = try await wave(Fixture(tags: [.copyright: id3], info: [("ICOP", info)]))

        let plan = try plan(url, TagSyncOptions(resolutionOrder: TagSyncOptions.defaultResolutionOrder), resolutions: ["copyright": .riffInfo])
        #expect(plan.changes.isEmpty)
    }

    // MARK: - BEXT description size

    @Test func aBEXTDescriptionCutAtTheChunkSizeIsFormattedDifferently() async throws {
        let long = String(repeating: "Rain on a tin roof, ", count: 16)
        let url = try await wave(Fixture(tags: [.comment: long], bext: [.description: long]))

        let description = try #require(try check(url).concept("description"))
        let bext = try #require(description.values.first { $0.slot.container == .bext })
        #expect(bext.value.utf8.count <= 256)
        #expect(description.state == .rendered)
        #expect(try plan(url, TagSyncOptions(resolutionOrder: TagSyncOptions.defaultResolutionOrder)).changes.isEmpty)
    }

    // MARK: - INFO gaps

    @Test(arguments: TagInfoGapPolicy.allCases)
    func anINFOFieldItsTagFillsFollowsThePolicy(_ policy: TagInfoGapPolicy) async throws {
        let url = try await wave(Fixture(tags: [.title: "Rain"], user: ["TRACKTITLE": "Rain"], info: [("IART", "Someone")]))

        let title = try #require(try TagContainerCheck.readAudio(url: url).read(policy).concept("title"))
        let plan = try plan(url, TagSyncOptions(infoGaps: policy))
        let infoFills = plan.changes.filter { $0.slot.container == .riffInfo }

        switch policy {
        case .reportOnly:
            #expect(title.state == .infoGap)
            #expect(title.infoGaps == [TagSlot(.riffInfo, .tag(.title))])
            #expect(infoFills.isEmpty)
        case .fill:
            #expect(title.state == .missing(in: [TagSlot(.riffInfo, .tag(.title))]))
            #expect(infoFills.map(\.after) == ["Rain"])

            let saved = try await save(plan, to: url)
            #expect(saved.riffInfoFields?.tagsToMirror == nil)
            #expect(try TagContainerCheck.readAudio(url: url).values.values[TagSlot(.riffInfo, .tag(.title))] == "Rain")
        case .ignore:
            #expect(title.state == .agree)
            #expect(infoFills.isEmpty)
        }
    }

    // MARK: - Creating containers

    @Test func createMissingAddsOnlyTheContainersAFillUses() async throws {
        let url = try await wave(Fixture(tags: [.title: "Rain", .comment: "Low punch"]))

        #expect(try plan(url).isEmpty)

        let plan = try plan(url, TagSyncOptions(createMissing: true), containers: [.id3, .riffInfo, .bext])
        #expect(plan.created == [.bext])
        #expect(plan.changes.map(\.slot) == [TagSlot(.bext, .bext(.description))])
    }

    /// Its BEXT is the iXML section, which needs no chunk of its own.
    @Test func aCAFIsFilledAcrossItsOwnContainers() async throws {
        let url = try await caf(Fixture(
            tags: [.title: "Rain", .comment: "Low punch"], user: ["FXNAME": "Drop"], packet: Self.packet(Self.alt("dc:title", "Rain"))
        ))
        #expect(TagSync.creatable(for: .caf) == [.iXMLUser, .iXMLBEXT, .xmp])

        let plan = try plan(url, TagSyncOptions(createMissing: true))
        #expect(plan.created == [.iXMLBEXT])

        let saved = try await save(plan, to: url)
        #expect(saved.bextDescription?.sequenceDescription == "Low punch")

        let report = try check(url)
        #expect(report.containers == [.id3, .cafInfo, .iXMLUser, .iXMLBEXT, .xmp])
        #expect(report.concept("title")?.state == .agree)
        #expect(report.concept("title")?.values.map(\.slot.container) == [.id3, .cafInfo, .iXMLUser, .xmp])
        #expect(report.concept("description")?.state == .agree)
    }

    // MARK: - XMP

    /// XMP names eight signatures and `other`, which says nothing about the tag.
    @Test(arguments: [("4/4", nil), ("4/8", nil), ("4/4", "other"), ("4/8", "other"), ("4/8", "3/4")] as [(String, String?)])
    func aTimeSignatureIsWrittenToXMPOnlyWhereItHasAName(tag: String, stored: String?) async throws {
        let property = stored.map { "<xmpDM:timeSignature>\($0)</xmpDM:timeSignature>" } ?? "<xmpDM:scene>1</xmpDM:scene>"
        let url = try await wave(Fixture(tags: [.timeSignature: tag], packet: Self.packet(property)))

        let concept = try check(url).concept("timeSignature")
        let changes = try plan(url, TagSyncOptions(resolutionOrder: TagSyncOptions.defaultResolutionOrder)).changes

        switch (tag, stored) {
        case ("4/4", _):
            #expect(changes.map(\.after) == ["4/4"])
        case (_, "3/4"):
            #expect(concept?.state == .conflict)
            #expect(changes.isEmpty)
        default:
            #expect(concept?.state != .conflict)
            #expect(concept?.missing.isEmpty != false)
            #expect(changes.isEmpty)
        }
    }

    @Test func anXMPFillWritesTheSlotAndItsMirrorAgrees() async throws {
        let url = try await wave(Fixture(
            tags: [.title: "TrackTitle", .keywords: "rain; thunder"],
            user: ["TRACKTITLE": "TrackTitle", "FXNAME": "FXName", "KEYWORDS": "rain; thunder"],
            packet: Self.packet("<riffinfo:name>TrackTitle</riffinfo:name>")
        ))

        let plan = try plan(url)
        #expect(Set(plan.changes.filter { $0.slot.container == .xmp }.map(\.concept)) == ["fxName", "keywords"])

        try await save(plan, to: url)

        let report = try check(url)
        #expect(report.concept("fxName")?.state == .agree)
        #expect(report.concept("keywords")?.state == .agree)
        #expect(report.concept("title")?.state == .agree)
    }

    // MARK: - UCS

    @Test func malformedIXMLIsLeftUntouchedByUCSSync() {
        let malformed = "<BWFXML><USER><CATEGORY>AMBIENCE</CATEGORY></USER>"
        var description = MetaAudioFileDescription(url: TestBundleResources.shared.tabla_wav, fileType: .wav, iXMLMetadata: malformed)

        description.syncUCSToIXML(category: "EXPLOSIONS", subCategory: "DESIGNED", catID: "EXPLDsgn")

        #expect(description.iXMLMetadata == malformed)
    }

    @Test func ucsSyncCreatesIXMLWhenAbsentAndDerivesTheFullCategory() throws {
        var description = MetaAudioFileDescription(url: TestBundleResources.shared.tabla_wav, fileType: .wav)

        description.syncUCSToIXML(category: "EXPLOSIONS", subCategory: "DESIGNED", catID: "EXPLDsgn")

        let ixml = try IXMLMetadata(xml: try #require(description.iXMLMetadata))
        #expect(ixml.ucsFields?.catID == "EXPLDsgn")
        #expect(ixml.userFields?.categoryFull == "EXPLOSIONS-DESIGNED")

        description.syncUCSToIXML(category: nil, subCategory: nil, catID: nil)
        #expect(try IXMLMetadata(xml: try #require(description.iXMLMetadata)).ucsFields == nil)
    }

    @Test func ucsResetOnAFileWithoutIXMLCreatesNone() {
        var description = MetaAudioFileDescription(url: TestBundleResources.shared.tabla_wav, fileType: .wav)
        description.syncUCSToIXML(category: nil, subCategory: nil, catID: nil)
        #expect(description.iXMLMetadata == nil)
    }
}

extension TagContainerRead {
    fileprivate func read(_ policy: TagInfoGapPolicy) -> TagContainerReport {
        report(containers: Set(TagContainer.allCases), infoGaps: policy)
    }
}
