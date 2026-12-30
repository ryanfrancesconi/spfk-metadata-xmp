import Foundation
import SPFKBase
@testable import SPFKMetadataXMP
import Testing

@Suite("XMPDynamicMedia editable video-metadata fields")
struct XMPMetadataAccessorTests {
    @Test("setting a field on a fresh empty document round-trips")
    func setOnEmptyDocumentRoundTrips() throws {
        var metadata = XMPDynamicMedia()
        metadata.scene = "INT. KITCHEN - DAY"

        let reparsed = try XMPDynamicMedia(xml: metadata.xml)
        #expect(reparsed.scene == "INT. KITCHEN - DAY")
    }

    @Test("setting all six fields round-trips")
    func setAllFieldsRoundTrips() throws {
        var metadata = XMPDynamicMedia()
        metadata.scene = "Scene 4"
        metadata.cameraAngle = "Wide Shot"
        metadata.logComment = "Boom shadow in frame 120"
        metadata.cameraModel = "iPhone 15 Pro"
        metadata.shotDate = "2026-07-12"
        metadata.shotLocation = "37.7749,-122.4194"

        let reparsed = try XMPDynamicMedia(xml: metadata.xml)
        #expect(reparsed.scene == "Scene 4")
        #expect(reparsed.cameraAngle == "Wide Shot")
        #expect(reparsed.logComment == "Boom shadow in frame 120")
        #expect(reparsed.cameraModel == "iPhone 15 Pro")
        #expect(reparsed.shotDate == "2026-07-12")
        #expect(reparsed.shotLocation == "37.7749,-122.4194")
    }

    @Test("setting a field preserves unrelated existing content")
    func setPreservesUnrelatedContent() throws {
        var metadata = try XMPDynamicMedia(xml: sample(named: "sample3.xml"))
        metadata.scene = "Scene 4"

        let reparsed = try XMPDynamicMedia(xml: metadata.xml)
        #expect(reparsed.scene == "Scene 4")
        // sample3-specific content should survive the round-trip untouched.
        #expect(reparsed.creatorTool == "Adobe Premiere Pro 2022.0 (Macintosh)")
        #expect(reparsed.videoFrameSize == CGSize(width: 1920, height: 1080))
        #expect(reparsed.markers?.count == 4)
    }

    @Test("updating an existing field replaces rather than duplicates")
    func updatingExistingFieldReplaces() throws {
        var metadata = XMPDynamicMedia()
        metadata.scene = "First"
        metadata.scene = "Second"

        let reparsed = try XMPDynamicMedia(xml: metadata.xml)
        #expect(reparsed.scene == "Second")
    }

    @Test("setting a field to nil removes it")
    func settingNilRemovesField() throws {
        var metadata = XMPDynamicMedia()
        metadata.scene = "Scene 4"
        metadata.scene = nil

        let reparsed = try XMPDynamicMedia(xml: metadata.xml)
        #expect(reparsed.scene == nil)
    }

    @Test("setting a field to empty string removes it")
    func settingEmptyStringRemovesField() throws {
        var metadata = XMPDynamicMedia()
        metadata.scene = "Scene 4"
        metadata.scene = ""

        let reparsed = try XMPDynamicMedia(xml: metadata.xml)
        #expect(reparsed.scene == nil)
    }

    @Test("editing a copy leaves the original unchanged")
    func editingACopyLeavesTheOriginal() {
        var original = XMPDynamicMedia()
        original.scene = "First"

        var copy = original
        copy.scene = "Second"

        #expect(original.scene == "First")
        #expect(!original.xml.contains("Second"))
        #expect(copy.xml.contains("Second"))
    }

    // MARK: - A field stored as an attribute

    private static let attributeFormPacket = """
    <x:xmpmeta xmlns:x="adobe:ns:meta/">
     <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
      <rdf:Description rdf:about="" xmlns:xmpDM="http://ns.adobe.com/xmp/1.0/DynamicMedia/" xmpDM:scene="A"/>
     </rdf:RDF>
    </x:xmpmeta>
    """

    /// Element and attribute forms, each counted once.
    private static func sceneOccurrences(in xml: String) -> Int {
        (xml.components(separatedBy: "<xmpDM:scene").count - 1) + (xml.components(separatedBy: "xmpDM:scene=").count - 1)
    }

    @Test("clearing a field stored as an attribute removes it")
    func clearingAnAttributeFormFieldRemovesIt() throws {
        var metadata = try XMPDynamicMedia(xml: Self.attributeFormPacket)
        try #require(metadata.scene == "A")

        metadata.scene = nil

        #expect(metadata.scene == nil)
        #expect(Self.sceneOccurrences(in: metadata.xml) == 0)
    }

    @Test("editing a field stored as an attribute leaves one copy")
    func editingAnAttributeFormFieldLeavesOneCopy() throws {
        var metadata = try XMPDynamicMedia(xml: Self.attributeFormPacket)
        try #require(metadata.scene == "A")

        metadata.scene = "B"

        #expect(metadata.scene == "B")
        #expect(Self.sceneOccurrences(in: metadata.xml) == 1, "\(metadata.xml)")
    }

    // MARK: - A packet as another app wrote it

    private static let wrappedPacket = """
    <?xpacket begin="\u{FEFF}" id="W5M0MpCehiHzreSzNTczkc9d"?>
    <x:xmpmeta xmlns:x="adobe:ns:meta/">
     <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
      <rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:xmpDM="http://ns.adobe.com/xmp/1.0/DynamicMedia/">
       <!-- from the camera report -->
       <xmpDM:scene>A</xmpDM:scene>
       <xmpDM:logComment> two  spaces </xmpDM:logComment>
       <dc:subject><rdf:Bag><rdf:li>one</rdf:li><rdf:li>two</rdf:li></rdf:Bag></dc:subject>
      </rdf:Description>
     </rdf:RDF>
    </x:xmpmeta>
                                                                                                        
    <?xpacket end="w"?>
    """

    @Test("an edit keeps the comments and the packet wrapper, and the toolkit reads only that edit")
    func anEditKeepsTheRestOfThePacket() throws {
        var metadata = try XMPDynamicMedia(xml: Self.wrappedPacket)
        metadata.scene = "B"
        let edited = metadata.xml

        #expect(edited.contains("<!-- from the camera report -->"))
        #expect(edited.hasPrefix("<?xpacket begin=\"\u{FEFF}\" id="))
        #expect(edited.hasSuffix("<?xpacket end=\"w\"?>"))
        #expect(try XMP.changedProperties(from: Self.wrappedPacket, to: edited).map(\.path) == ["xmpDM:scene"])

        let merged = try #require(try XMP.merging(changesFrom: Self.wrappedPacket, to: edited, onto: Self.wrappedPacket))
        #expect(try XMPDynamicMedia(xml: merged).scene == "B")
        #expect(try XMP.changedProperties(from: Self.wrappedPacket, to: merged).map(\.path) == ["xmpDM:scene"])
    }

    /// A caller compares it with the text it holds to tell whether anything was edited. The second
    /// packet is in the form library rows were stored in before.
    @Test("an unedited packet is returned as it was read", arguments: [
        wrappedPacket,
        """
        <?xml version="1.0" encoding="utf-8" standalone="no"?>
        <x:xmpmeta xmlns:x="adobe:ns:meta/">
        \t<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
        \t\t<rdf:Description rdf:about="" xmlns:xmpDM="http://ns.adobe.com/xmp/1.0/DynamicMedia/">
        \t\t\t<xmpDM:logComment>&quot;a&quot;&#10;it&apos;s</xmpDM:logComment>
        \t\t\t<xmpDM:scene />
        \t\t</rdf:Description>
        \t</rdf:RDF>
        </x:xmpmeta>
        """,
    ])
    func anUneditedPacketIsReturnedAsRead(packet: String) throws {
        var metadata = try XMPDynamicMedia(xml: packet)
        #expect(metadata.xml == packet)

        let scene = metadata.scene
        metadata.scene = "Changed"
        #expect(metadata.xml != packet)

        metadata.scene = scene
        #expect(metadata.xml == packet)
    }
}
