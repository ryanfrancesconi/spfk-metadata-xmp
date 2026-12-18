// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKBaseTesting
import SPFKMetadataImage
import SPFKTesting
import Testing
@testable import SPFKMetadataXMP

/// A production field saved on a HEIC with a gain map lands in the primary image's XMP.
@Suite(.tags(.file, .xmp))
final class HEIFGainMapProductionFieldTests: BinTestCase {
    func edit(_ url: URL, scene: String) throws {
        let baseline = try #require(try ImageXMP.packet(from: url))
        var media = try XMPDynamicMedia(xml: baseline)
        media.scene = scene
        try XMPEdit(baseline: baseline, edited: media.xml).applyProductionFieldsThroughImageIO(to: url)
    }

    @Test func sceneLandsInThePrimaryImagesPacket() throws {
        let url = bin.appendingPathComponent("gainmap.heic")
        try FileManager.default.copyItem(at: TestBundleResources.shared.heif_gainmap_xmp, to: url)

        try edit(url, scene: "Scene 1")

        let packet = try #require(try StillImageContainers(url: url).xmpPacket)
        #expect(packet.contains("Primary"))
        #expect(try XMPDynamicMedia(xml: packet).scene == "Scene 1")

        let raw = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        #expect(raw.components(separatedBy: "Scene 1").count == 2)
    }
}
