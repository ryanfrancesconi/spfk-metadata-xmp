// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import ImageIO
import SPFKMetadataImage
import SPFKTesting
import Testing
@testable import SPFKMetadataXMP

/// A raw packet edit, as the XMP tab makes one, leaves a still's containers consistent: the packet
/// ends as the edit made it, a modeled field the edit changed reaches the IIM and EXIF copies
/// holding it, and every other IIM dataset and EXIF tag keeps its value. The baseline is the
/// toolkit's read, which is what the tab shows for a DNG.
@Suite(.tags(.file), .serialized)
struct StillImageXMPPacketEditTests {
    static let drifted = [
        TestBundleResources.shared.containers_drift_jpg,
        TestBundleResources.shared.containers_drift_tif,
        TestBundleResources.shared.containers_drift_heic,
        TestBundleResources.shared.containers_drift_dng,
    ]

    private static let dynamicMedia = "http://ns.adobe.com/xmp/1.0/DynamicMedia/"
    private static let objectName: UInt8 = 5
    private static let xpTitle: UInt16 = 0x9C9B

    private func copy(_ source: URL) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)-\(source.lastPathComponent)")
        try FileManager.default.copyItem(at: source, to: url)
        return url
    }

    /// Edits the toolkit's read of the file with `writes` and saves the edit.
    private func edit(_ url: URL, _ writes: [XMPPropertyWrite]) throws {
        let baseline = try XMP.parse(url: url)
        let edited = try XMP.applying(writes, toPacket: baseline)
        try StillImageXMP.applyChanges(from: baseline, to: edited, url: url)
    }

    @Test(arguments: drifted)
    func aProductionFieldEditLeavesIIMAndEXIFAlone(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }
        let before = try StillImageContainers(url: url)

        try edit(url, [.simple(namespace: Self.dynamicMedia, name: "logComment", value: "Edited log")])

        let after = try StillImageContainers(url: url)
        #expect(after.iim == before.iim)
        #expect(after.exif == before.exif)

        for field in XMPField.allCases {
            #expect(after.values(of: field) == before.values(of: field), "\(field)")
        }

        let logComment = XMPPropertyRead(namespace: Self.dynamicMedia, name: "logComment")
        #expect(try XMP.getProperties([logComment], inPacket: #require(after.xmpPacket)) == [["Edited log"]])
        #expect(CGImageSourceCreateWithURL(url as CFURL, nil).map(CGImageSourceGetStatus) == .statusComplete)
    }

    @Test(arguments: drifted)
    func aTitleEditReachesIIMAndEXIFAndNothingElse(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }
        let before = try StillImageContainers(url: url)

        try edit(url, [.localized(namespace: XMPField.title.namespace, name: "title", value: "New Title")])

        let after = try StillImageContainers(url: url)

        for container in before.values(of: .title).keys {
            #expect(after.values(of: .title)[container] == ["New Title"], "\(container)")
        }

        #expect(after.values(of: .title).keys.sorted { $0.rawValue < $1.rawValue }
            == before.values(of: .title).keys.sorted { $0.rawValue < $1.rawValue })

        #expect(after.iim?.filter { $0.key != Self.objectName } == before.iim?.filter { $0.key != Self.objectName })
        #expect(after.exif?.filter { $0.key != Self.xpTitle } == before.exif?.filter { $0.key != Self.xpTitle })

        for field in XMPField.allCases where field != .title {
            #expect(after.values(of: field) == before.values(of: field), "\(field)")
        }
    }

    /// The fixtures hold a develop setting, an empty property and one in a namespace nothing here
    /// knows, each of which a re-serialization can lose.
    @Test(arguments: drifted)
    func aPacketEditKeepsThePacketsOtherProperties(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }

        let kept = [
            XMPPropertyRead(namespace: "http://ns.adobe.com/camera-raw-settings/1.0/", name: "Exposure2012"),
            XMPPropertyRead(namespace: "http://ns.adobe.com/camera-raw-defaults/1.0/", name: "LookName"),
            XMPPropertyRead(namespace: "http://ns.spongefork.com/fixture/1.0/", name: "Note"),
        ]

        try edit(url, [.localized(namespace: XMPField.title.namespace, name: "title", value: "New Title")])

        let after = try #require(try StillImageContainers(url: url).xmpPacket)
        #expect(try XMP.getProperties(kept, inPacket: after) == [["+0.50"], [""], ["Kept as written"]])
        #expect(after.contains("crd:LookName"))
    }

    @Test(arguments: drifted)
    func identicalPacketEditsDoNotGrowTheFile(source: URL) throws {
        let url = try copy(source)
        defer { try? FileManager.default.removeItem(at: url) }

        var sizes: [Int] = []
        for _ in 1 ... 10 {
            try edit(url, [
                .localized(namespace: XMPField.title.namespace, name: "title", value: "Same Title"),
                .simple(namespace: Self.dynamicMedia, name: "logComment", value: "Same log"),
            ])
            sizes.append(try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int))
        }

        #expect(sizes[9] == sizes[0], "\(sizes)")
        #expect(try StillImageContainers(url: url).values(of: .title)[.xmp] == ["Same Title"])
    }
}
