// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import ImageIO
import SPFKMetadataImage
import SPFKTesting
import Testing
@testable import SPFKMetadataXMP

/// A save leaves a still's containers consistent: a field it changes reaches every container
/// holding it, and a container holding a field it did not change keeps its value. Run the way an
/// app saves: every field as ImageIO reads the file, one edited, the empty ones cleared.
@Suite(.tags(.file), .serialized)
struct StillImageXMPTests {
    static let drifted = [
        TestBundleResources.shared.containers_drift_jpg,
        TestBundleResources.shared.containers_drift_tif,
        TestBundleResources.shared.containers_drift_heic,
        TestBundleResources.shared.containers_drift_dng,
    ]

    private func copy(_ source: URL) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)-\(source.lastPathComponent)")
        try FileManager.default.copyItem(at: source, to: url)
        return url
    }

    /// Reads every field as ImageIO shows them, applies `edit`, and writes them all back with the
    /// empty ones cleared.
    private func save(_ url: URL, edit: (inout XMPMetadata) -> Void) throws {
        var metadata = try ImageXMP.readMetadata(from: url)
        edit(&metadata)
        let empty = Set(XMPField.allCases.filter { metadata[$0].isEmpty })
        try StillImageXMP.writeMetadata(metadata, clearing: empty, url: url)
    }

    @Test(arguments: drifted)
    func anEditedFieldReachesEveryContainerHoldingIt(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }
        let before = try StillImageContainers(url: url)

        try save(url) {
            $0[.title] = ["New Title"]
            $0[.description] = ["New Description"]
            $0[.creators] = ["New Creator"]
            $0[.keywords] = ["new1", "new2"]
        }

        let after = try StillImageContainers(url: url)

        for container in before.values(of: .title).keys {
            #expect(after.values(of: .title)[container] == ["New Title"], "\(container)")
            #expect(after.values(of: .description)[container] == ["New Description"], "\(container)")
        }

        #expect(after.values(of: .creators)[.xmp] == ["New Creator"])
        #expect(after.values(of: .creators)[.exif] == ["New Creator"])
        #expect(after.values(of: .keywords)[.xmp] == ["new1", "new2"])
        #expect(after.values(of: .keywords)[.exif] == ["new1; new2"])

        if before.iim != nil {
            #expect(after.values(of: .creators)[.iim] == ["New Creator"])
            #expect(after.values(of: .keywords)[.iim] == ["new1", "new2"])
        }

        #expect(CGImageSourceCreateWithURL(url as CFURL, nil).map(CGImageSourceGetStatus) == .statusComplete)
    }

    @Test(arguments: drifted)
    func containersKeepTheFieldsASaveDidNotChange(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }
        let before = try StillImageContainers(url: url)

        try save(url) { $0[.headline] = ["New Headline"] }

        let after = try StillImageContainers(url: url)

        for field in [XMPField.title, .description, .creators, .keywords, .copyright, .city] {
            #expect(after.values(of: field) == before.values(of: field), "\(field)")
        }

        #expect(after.values(of: .headline)[.xmp] == ["New Headline"])
        #expect(try ImageXMP.readMetadata(from: url)[.headline] == ["New Headline"])
    }

    /// An app keeps the fields it read before its first save, so a second save must see the file
    /// the way that read did.
    @Test(arguments: drifted)
    func aSecondSaveFromTheSameReadKeepsTheOtherFields(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }
        let before = try StillImageContainers(url: url)

        var metadata = try ImageXMP.readMetadata(from: url)
        let empty = Set(XMPField.allCases.filter { metadata[$0].isEmpty })

        for title in ["First Title", "Second Title"] {
            metadata[.title] = [title]
            try StillImageXMP.writeMetadata(metadata, clearing: empty, url: url)
        }

        let after = try StillImageContainers(url: url)

        for field in [XMPField.description, .creators, .keywords, .copyright, .city] {
            #expect(after.values(of: field) == before.values(of: field), "\(field)")
        }
    }

    @Test(arguments: drifted)
    func clearingAFieldRemovesItFromEveryContainer(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }

        try save(url) { $0[.title] = [] }

        #expect(try StillImageContainers(url: url).values(of: .title).isEmpty)
    }

    /// The fixtures hold a develop setting, an empty property and one in a namespace nothing here
    /// knows, each of which a re-serialization through ImageIO can lose.
    @Test(arguments: drifted)
    func aSaveKeepsThePacketsOtherProperties(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }

        let kept = [
            XMPPropertyRead(namespace: "http://ns.adobe.com/camera-raw-settings/1.0/", name: "Exposure2012"),
            XMPPropertyRead(namespace: "http://ns.adobe.com/camera-raw-defaults/1.0/", name: "LookName"),
            XMPPropertyRead(namespace: "http://ns.spongefork.com/fixture/1.0/", name: "Note"),
        ]

        let before = try #require(try StillImageContainers(url: url).xmpPacket)
        try save(url) { $0[.title] = ["New Title"] }
        let after = try #require(try StillImageContainers(url: url).xmpPacket)

        #expect(try XMP.getProperties(kept, inPacket: after) == XMP.getProperties(kept, inPacket: before))
        #expect(try XMP.getProperties(kept, inPacket: after) == [["+0.50"], [""], ["Kept as written"]])
        #expect(after.contains("crd:LookName"))
    }

    private static let fixtureNamespace = "http://ns.spongefork.com/fixture/1.0/"
    private static let large = (0 ..< 9000).map { String(format: "filler%05d", $0) }.joined(separator: " ")

    /// The file's whole packet, a JPEG's extension merged back in.
    private func wholePacket(_ url: URL) throws -> String {
        let containers = try StillImageContainers(url: url)
        let packet = try #require(containers.xmpPacket)
        return try containers.extendedXMP.map { try #require(try XMP.mergingJPEGExtension($0, into: packet)) } ?? packet
    }

    /// A JPEG packet past one segment is split into extended XMP, which a later save keeps.
    @Test func aJPEGPacketPastOneSegmentIsKeptAsExtendedXMP() throws {
        let url = try copy(TestBundleResources.shared.containers_drift_jpg)
        defer { try? FileManager.default.removeItem(at: url) }

        try StillImageXMP.writeProperties(namespace: Self.fixtureNamespace, values: ["Large": Self.large], url: url)
        #expect(try StillImageContainers(url: url).extendedXMP != nil)

        try save(url) { $0[.title] = ["New Title"] }

        let large = XMPPropertyRead(namespace: Self.fixtureNamespace, name: "Large")
        #expect(try XMP.getProperties([large], inPacket: wholePacket(url)) == [[Self.large]])
        #expect(try StillImageContainers(url: url).values(of: .title)[.xmp] == ["New Title"])
        #expect(try ImageXMP.readMetadata(from: url)[.title] == ["New Title"])
        #expect(CGImageSourceCreateWithURL(url as CFURL, nil).map(CGImageSourceGetStatus) == .statusComplete)
    }

    /// A value too long for a JPEG's EXIF or IIM segment is saved to XMP, and removed from those.
    @Test func aJPEGValuePastOneSegmentStillSaves() throws {
        let url = try copy(TestBundleResources.shared.containers_drift_jpg)
        defer { try? FileManager.default.removeItem(at: url) }

        try save(url) { $0[.description] = [Self.large] }

        let after = try StillImageContainers(url: url)
        #expect(try XMP.getProperties([XMPPropertyRead(namespace: XMPField.description.namespace, name: "description")], inPacket: wholePacket(url)) == [[Self.large]])
        #expect(after.values(of: .description)[.iim] == nil)
        #expect(after.values(of: .description)[.exif] == nil)
        #expect(CGImageSourceCreateWithURL(url as CFURL, nil).map(CGImageSourceGetStatus) == .statusComplete)
    }

    /// The writer reuses the space its earlier rewrite appended, so a TIFF does not grow per save.
    @Test(arguments: [TestBundleResources.shared.containers_drift_tif, TestBundleResources.shared.containers_drift_dng, TestBundleResources.shared.containers_drift_heic])
    func repeatedSavesDoNotGrowTheFile(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }

        var sizes: [Int] = []
        for index in 1 ... 10 {
            try save(url) { $0[.title] = [String(format: "Title %02d", index)] }
            sizes.append(try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int))
        }

        #expect(sizes[9] == sizes[0], "\(sizes)")
        #expect(try ImageXMP.readMetadata(from: url)[.title] == ["Title 10"])
    }

    /// Saves of different fields each leave a different container value at the end of the file,
    /// which the next save must still reclaim.
    @Test(arguments: [TestBundleResources.shared.containers_drift_tif, TestBundleResources.shared.containers_drift_dng, TestBundleResources.shared.containers_drift_heic])
    func savesOfDifferentFieldsDoNotGrowTheFile(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }

        var sizes: [Int] = []
        for index in 1 ... 10 {
            try save(url) {
                if index.isMultiple(of: 2) {
                    $0[.headline] = [String(format: "Headline %02d", index)]
                } else {
                    $0[.title] = [String(format: "Title %02d", index)]
                }
            }
            sizes.append(try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int))
        }

        #expect(sizes[9] == sizes[1], "\(sizes)")
    }
}
