// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKMetadataImage
import SPFKMetadataXMP
import SPFKTesting
import Testing

/// Named property changes applied to a packet change only what they name.
@Suite(.tags(.xmp))
struct XMPPacketPatchTests {
    static let dm = "http://ns.adobe.com/xmp/1.0/DynamicMedia/"
    static let dc = "http://purl.org/dc/elements/1.1/"

    let modeled = XMPOwnership(claims: XMPFieldClaims()).namespaces

    /// A namespace no other test registers, since the toolkit's registry lives for the process.
    func uniqueNamespace(_ name: String = #function) -> String {
        "http://ns.example.com/xmp-packet-patch/\(name.filter(\.isLetter))/\(UUID().uuidString)/"
    }

    /// A packet holding one property in `uri` under `prefix`, written as text so the toolkit has
    /// not seen the namespace before parsing it.
    func literalPacket(uri: String, prefix: String, body: String) -> String {
        """
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
        <rdf:Description rdf:about="" xmlns:\(prefix)="\(uri)">\(body)</rdf:Description></rdf:RDF></x:xmpmeta>
        """
    }

    func patch(_ packet: String, _ patch: XMPPacketPatch) throws -> (packet: String, removing: Set<String>) {
        try patch.applied(to: packet, modeled: modeled)
    }

    func refusals(_ packet: String, _ patch: XMPPacketPatch) -> [XMPPacketReview.Refusal] {
        do {
            _ = try patch.applied(to: packet, modeled: modeled)
            return []
        } catch {
            return error.refusals
        }
    }

    func paths(from baseline: String?, to edited: String) throws -> [String] {
        try XMP.changedProperties(from: baseline, to: edited).map(\.path)
    }

    // MARK: - Real packets

    /// The packet as TorchTag shows it, `""` for a file holding none.
    static func shownPacket(_ url: URL) throws -> String {
        if url.pathExtension.lowercased() == "heic" {
            return try ImageXMP.packet(from: url) ?? ""
        }

        do {
            return try XMP.parse(url: url)
        } catch XMPReadError.noPacket {
            return ""
        }
    }

    @Test(arguments: [
        TestBundleResources.shared.sample_mov,
        TestBundleResources.shared.containers_drift_dng,
        TestBundleResources.shared.sharksandwich_heic,
    ])
    func settingOnePropertyChangesOnlyIt(url: URL) throws {
        let packet = try Self.shownPacket(url)
        let patched = try patch(packet, XMPPacketPatch(set: ["xmpDM:director": .text("Dana Lee")])).packet

        #expect(try paths(from: packet.isEmpty ? nil : packet, to: patched) == ["xmpDM:director"])
        #expect(try XMP.getProperties([XMPPropertyRead(namespace: Self.dm, name: "director")], inPacket: patched) == [["Dana Lee"]])
    }

    // MARK: - Arrays

    @Test func anArrayKeepsItsFormAndANewOneIsABag() throws {
        let uri = uniqueNamespace()
        let packet = literalPacket(uri: uri, prefix: "pa", body: """
        <pa:Ordered><rdf:Seq><rdf:li>a</rdf:li></rdf:Seq></pa:Ordered>\
        <pa:Unordered><rdf:Bag><rdf:li>a</rdf:li></rdf:Bag></pa:Unordered>
        """)

        let patched = try patch(packet, XMPPacketPatch(set: [
            "pa:Ordered": .items(["b", "c"]),
            "pa:Unordered": .items(["b", "c"]),
            "pa:New": .items(["b"]),
        ])).packet

        #expect(patched.contains(try Regex(#"<pa:Ordered>\s*<rdf:Seq>"#)))
        #expect(patched.contains(try Regex(#"<pa:Unordered>\s*<rdf:Bag>"#)))
        #expect(patched.contains(try Regex(#"<pa:New>\s*<rdf:Bag>"#)))
        #expect(try XMP.getProperties([XMPPropertyRead(namespace: uri, name: "Ordered", isArray: true)], inPacket: patched) == [["b", "c"]])
    }

    /// A list over an `rdf:Alt` or a simple value would change the property's form.
    @Test func aListOverAnotherFormIsRefused() throws {
        let packet = try XMP.applying([
            .localized(namespace: Self.dc, name: "title", value: "Title"),
            .simple(namespace: Self.dm, name: "scene", value: "1"),
        ], toPacket: nil)

        let refused = refusals(packet, XMPPacketPatch(set: ["dc:title": .items(["a"]), "xmpDM:scene": .items(["a"])]))
        #expect(refused.map(\.property) == ["dc:title", "xmpDM:scene"])
        #expect(refused.allSatisfy { $0.reason.hasPrefix("can't be written: ") })
    }

    // MARK: - Namespaces

    @Test func aNewPrefixWritesUnderItsDeclaredURI() throws {
        let uri = uniqueNamespace()
        let patched = try patch("", XMPPacketPatch(set: ["pn:Note": .text("hello")], namespaces: ["pn": uri])).packet

        #expect(try XMP.getProperties([XMPPropertyRead(namespace: uri, name: "Note")], inPacket: patched) == [["hello"]])
    }

    @Test func anUndeclaredPrefixIsRefusedNamingIt() throws {
        let refused = refusals("", XMPPacketPatch(set: ["undeclaredpatchprefix:Note": .text("hello")]))
        #expect(refused == [.init(property: "undeclaredpatchprefix:Note", reason: "the prefix undeclaredpatchprefix is not declared; name its URI in namespaces")])
    }

    @Test func aPrefixInThePacketResolvesWithoutDeclaration() throws {
        let uri = uniqueNamespace()
        let packet = literalPacket(uri: uri, prefix: "pp", body: "<pp:Note>old</pp:Note>")

        let patched = try patch(packet, XMPPacketPatch(set: ["pp:Note": .text("new")])).packet
        #expect(try XMP.getProperties([XMPPropertyRead(namespace: uri, name: "Note")], inPacket: patched) == [["new"]])
    }

    /// Settles what the toolkit's parse does: a packet's own namespaces are registered with the
    /// prefix the packet uses, so a later registration under another prefix returns that one.
    @Test func parsingAPacketRegistersItsNamespaces() throws {
        let uri = uniqueNamespace()
        let packet = literalPacket(uri: uri, prefix: "pr", body: "<pr:Note>x</pr:Note>")

        _ = try XMP.changedProperties(from: nil, to: packet)
        #expect(try XMP.registerNamespace(uri, suggestedPrefix: "other") == "pr")
    }

    /// A prefix declared for a URI when another URI already holds that prefix: the toolkit gives the
    /// URI a prefix of its own, and the write lands under the declared URI.
    @Test func aDeclaredPrefixTakenByAnotherURIWritesUnderTheDeclaredURI() throws {
        let uri = uniqueNamespace()
        let patched = try patch("", XMPPacketPatch(set: ["dc:Thing": .text("x")], namespaces: ["dc": uri])).packet

        let keys = try XMP.changedProperties(from: nil, to: patched)
        #expect(keys.map(\.namespace) == [uri])
        #expect(keys.first?.path != "dc:Thing")
        #expect(try XMP.getProperties([XMPPropertyRead(namespace: uri, name: "Thing")], inPacket: patched) == [["x"]])
    }

    /// `removing` names what the review sees, with the toolkit's prefix rather than the entry's.
    @Test func removingIsSpelledWithTheToolkitsPrefix() throws {
        let uri = uniqueNamespace()
        let packet = literalPacket(uri: uri, prefix: "pk", body: "<pk:Note>x</pk:Note><pk:Kept>y</pk:Kept>")

        let result = try patch(packet, XMPPacketPatch(remove: ["alias:Note"], namespaces: ["alias": uri]))
        #expect(result.removing == ["pk:Note"])
        #expect(try paths(from: packet, to: result.packet) == ["pk:Note"])

        let review = try XMPPacketReview(
            current: packet, edited: result.packet, ownership: XMPOwnership(claims: XMPFieldClaims()), allowRemoving: result.removing
        )
        #expect(review.isAccepted)
        #expect(review.changed == ["pk:Note"])
    }

    // MARK: - Structs

    func holds(_ packet: String, _ field: String, _ value: String) -> Bool {
        packet.contains("<\(field)>\(value)</\(field)>") || packet.contains("\(field)=\"\(value)\"")
    }

    @Test func structFieldsAreSetAndRemovedAndTheLastRemovalRemovesTheStruct() throws {
        let uri = uniqueNamespace()
        let namespaces = ["ps": uri]

        let set = try patch("", XMPPacketPatch(set: ["ps:Info": .fields(["ps:A": "1", "ps:B": "2"])], namespaces: namespaces)).packet
        #expect(holds(set, "ps:A", "1"))
        #expect(holds(set, "ps:B", "2"))

        let oneRemoved = try patch(set, XMPPacketPatch(remove: ["ps:Info/ps:A"], namespaces: namespaces))
        #expect(!holds(oneRemoved.packet, "ps:A", "1"))
        #expect(holds(oneRemoved.packet, "ps:B", "2"))
        #expect(oneRemoved.removing == ["ps:Info"])

        let bothRemoved = try patch(oneRemoved.packet, XMPPacketPatch(remove: ["ps:Info/ps:B"], namespaces: namespaces)).packet
        #expect(!bothRemoved.contains("ps:Info"))
    }

    @Test func aFieldInAnotherNamespaceThanItsStructIsRefused() throws {
        let refused = refusals("", XMPPacketPatch(set: ["xmpDM:Info": .fields(["dc:A": "1"])]))
        #expect(refused == [.init(property: "xmpDM:Info", reason: "the field dc:A is in another namespace than its struct")])
    }

    // MARK: - Refusals

    @Test func emptyValuesBadPathsAndConflictsAreRefused() throws {
        let refused = refusals("", XMPPacketPatch(
            set: [
                "xmpDM:scene": .text(""),
                "xmpDM:shotName": .items([]),
                "xmpDM:director": .text("Dana"),
                "xmpDM:Info/xmpDM:A": .text("1"),
                "noprefix": .text("x"),
            ],
            remove: ["xmpDM:director"]
        ))

        #expect(Dictionary(uniqueKeysWithValues: refused.map { ($0.property, $0.reason) }) == [
            "xmpDM:scene": "empty; use remove to remove it",
            "xmpDM:shotName": "empty; use remove to remove it",
            "xmpDM:director": "both set and removed",
            "xmpDM:Info/xmpDM:A": "set a struct's fields with an object of fields on the struct",
            "noprefix": "not a prefix:Name path",
        ])
    }

    @Test func textOverAnArrayIsRefusedByTheToolkit() throws {
        let packet = try XMP.applying([.array(namespace: Self.dc, name: "subject", values: ["a"])], toPacket: nil)
        let refused = refusals(packet, XMPPacketPatch(set: ["dc:subject": .text("b")]))

        #expect(refused.map(\.property) == ["dc:subject"])
        #expect(refused.first?.reason.hasPrefix("can't be written: ") == true)
    }
}
