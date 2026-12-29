// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKMetadataXMP
import Testing

/// Merging an edit into a stored packet without a file.
@Suite
struct PacketMergeTests {
    private static let dc = "http://purl.org/dc/elements/1.1/"
    private static let photoshop = "http://ns.adobe.com/photoshop/1.0/"

    private static func packet(_ body: String) -> String {
        """
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
        <rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/">
        \(body)
        </rdf:Description></rdf:RDF></x:xmpmeta>
        """
    }

    private static let title = XMPPropertyRead(namespace: dc, name: "title")
    private static let city = XMPPropertyRead(namespace: photoshop, name: "City")

    @Test func anEditIsAppliedOverAPropertyTheCurrentPacketGainedElsewhere() throws {
        let baseline = Self.packet("<photoshop:State>Lisboa</photoshop:State>")
        let edited = Self.packet("<photoshop:State>Lisboa</photoshop:State><dc:title><rdf:Alt><rdf:li xml:lang=\"x-default\">New</rdf:li></rdf:Alt></dc:title>")
        let current = Self.packet("<photoshop:State>Lisboa</photoshop:State><photoshop:City>Porto</photoshop:City>")

        let merged = try #require(try XMP.merging(changesFrom: baseline, to: edited, onto: current))

        #expect(try XMP.getProperties([Self.title, Self.city], inPacket: merged) == [["New"], ["Porto"]])
        #expect(merged.hasPrefix("<?xpacket begin="))
    }

    @Test func aPropertyRemovedByTheEditIsRemovedFromTheCurrentPacket() throws {
        let baseline = Self.packet("<photoshop:City>Porto</photoshop:City><photoshop:State>Lisboa</photoshop:State>")
        let edited = Self.packet("<photoshop:State>Lisboa</photoshop:State>")

        let merged = try #require(try XMP.merging(changesFrom: baseline, to: edited, onto: baseline))

        #expect(try XMP.getProperties([Self.city], inPacket: merged) == [[]])
    }

    @Test func aMergeLeavingNoPropertiesIsNil() throws {
        let baseline = Self.packet("<photoshop:City>Porto</photoshop:City><photoshop:State>Lisboa</photoshop:State>")
        let edited = Self.packet("<photoshop:State>Lisboa</photoshop:State>")
        let current = Self.packet("<photoshop:City>Porto</photoshop:City>")

        #expect(try XMP.merging(changesFrom: baseline, to: edited, onto: current) == nil)
    }

    @Test func onlyTheEditedPropertyIsReportedChanged() throws {
        let baseline = Self.packet("<photoshop:City>Porto</photoshop:City><photoshop:State>Lisboa</photoshop:State>")
        let edited = Self.packet("<photoshop:City>Faro</photoshop:City><photoshop:State>Lisboa</photoshop:State>")

        #expect(try XMP.changedProperties(from: baseline, to: edited) == [
            XMPPropertyKey(namespace: Self.photoshop, path: "photoshop:City"),
        ])
    }

    private static func title(_ text: String) -> String {
        "<dc:title><rdf:Alt><rdf:li xml:lang=\"x-default\">\(text)</rdf:li></rdf:Alt></dc:title>"
    }

    private static func subject(_ items: String...) -> String {
        "<dc:subject><rdf:Bag>\(items.map { "<rdf:li>\($0)</rdf:li>" }.joined())</rdf:Bag></dc:subject>"
    }

    /// Each form a property takes is read as text, a struct as none.
    @Test func changesCarryTheTextOfEachForm() throws {
        let details = { (city: String) in "<photoshop:Info rdf:parseType=\"Resource\"><photoshop:Place>\(city)</photoshop:Place></photoshop:Info>" }
        let baseline = Self.packet(Self.title("Old") + Self.subject("a", "b") + "<photoshop:City>Porto</photoshop:City>" + details("x"))
        let edited = Self.packet(Self.title("New") + Self.subject("a", "c") + "<photoshop:State>Faro</photoshop:State>" + details("y"))

        let changes = try XMP.propertyChanges(from: baseline, to: edited)
        #expect(changes.map(\.key.path) == ["dc:subject", "dc:title", "photoshop:City", "photoshop:Info", "photoshop:State"])
        #expect(changes.map(\.before) == [["a", "b"], ["Old"], ["Porto"], [], []])
        #expect(changes.map(\.after) == [["a", "c"], ["New"], [], [], ["Faro"]])
        #expect(changes.map(\.isRemoval) == [false, false, true, false, false])
    }

    /// The named properties go back, one the source lacks is removed, and the rest of the edit stays.
    @Test func replacingPutsBackOnlyTheNamedProperties() throws {
        let baseline = Self.packet(Self.title("Old") + "<photoshop:City>Porto</photoshop:City>")
        let edited = Self.packet(Self.title("New") + "<photoshop:City>Faro</photoshop:City><photoshop:State>Algarve</photoshop:State>")
        let keys = ["photoshop:City", "photoshop:State"].map { XMPPropertyKey(namespace: Self.photoshop, path: $0) }

        let replaced = try XMP.replacing(keys, from: baseline, inPacket: edited)
        #expect(try XMP.propertyChanges(from: baseline, to: replaced).map(\.after) == [["New"]])
    }
}
