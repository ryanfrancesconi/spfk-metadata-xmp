// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKMetadataImage
import SPFKMetadataXMP
import Testing

/// Every XMP property gets one owner, so a packet edit never fights the store that writes it.
@Suite
struct XMPOwnershipTests {
    static let dc = "http://purl.org/dc/elements/1.1/"
    static let dm = "http://ns.adobe.com/xmp/1.0/DynamicMedia/"
    static let product = "http://ns.example.com/product/1.0/"

    let claims = XMPFieldClaims(
        fields: [.title: "tag.title", .creators: "tag.creator", .contactEmail: "tag.contactEmail", .contactCity: "tag.contactCity"],
        productionHints: [.scene: "xmp.xmpDM:scene"],
        productNamespaces: [XMPModeledNamespace(uri: product, prefix: "product")]
    )

    @Test func aClaimedFieldOwnsItsProperty() {
        let table = XMPOwnership(claims: claims)
        #expect(table.owners(of: XMPPropertyKey(namespace: Self.dc, path: "dc:title")) == [.field("tag.title")])
        #expect(table.owners(of: XMPPropertyKey(namespace: Self.dc, path: "dc:creator")) == [.field("tag.creator")])
    }

    /// Label, label color and copyright status have no field, and a `.tags` save rewrites them.
    @Test func anUnclaimedModeledFieldIsReadOnly() {
        let table = XMPOwnership(claims: claims)
        #expect(table.owners(of: XMPPropertyKey(namespace: "http://ns.adobe.com/xap/1.0/", path: "xmp:Label")) == [.readOnly])
        #expect(table.owners(of: XMPPropertyKey(namespace: "http://ns.adobe.com/xap/1.0/rights/", path: "xmpRights:Marked")) == [.readOnly])
    }

    @Test func productionFieldsAreXMPWithTheirFieldAsAHint() throws {
        let table = XMPOwnership(claims: claims)
        let scene = try #require(table.properties.first { $0.path == "xmpDM:scene" })
        #expect(scene.owner == .xmp)
        #expect(scene.fieldHint == "xmp.xmpDM:scene")
        #expect(table.owners(of: XMPPropertyKey(namespace: Self.dm, path: "xmpDM:cameraAngle")) == [.xmp])
    }

    @Test func datesAreTypedAsDates() throws {
        let table = XMPOwnership(claims: claims)
        #expect(table.properties.first { $0.path == "xmpDM:shotDate" }?.valueType == .date)
        #expect(table.properties.first { $0.path == "xmp:CreateDate" }?.valueType == .date)
        #expect(table.properties.first { $0.path == "xmpDM:scene" }?.valueType == .simple)
    }

    @Test(arguments: [
        "2026", "2026-07", "2026-07-13", "2026-07-13T20:16", "2026-07-13T20:16:10",
        "2026-07-13T20:16:10-07:00", "2026-07-13T20:16:10.25Z", "2026-07-13T20:16+05:30",
    ])
    func anXMPDateIsAccepted(_ text: String) {
        #expect(XMPDate.isValid(text))
    }

    @Test(arguments: [
        "", "March 3", "26-07-13", "2026-13-01", "2026-02-30", "2026-07-13 20:16:10", "2026-07-13T24:00",
        "2026-07-13T20", "2026-07-13T20:16:10-0700", "2026-07-13T20:16:10+25:00", "2026-07-13T",
    ])
    func anythingElseIsRefused(_ text: String) {
        #expect(!XMPDate.isValid(text))
    }

    /// One top-level struct, several owners: a diff reaching it must answer for each.
    @Test func aStructListsAnOwnerPerField() throws {
        let table = XMPOwnership(claims: claims)
        let key = XMPPropertyKey(namespace: XMPField.contactEmail.namespace, path: "\(XMPField.contactEmail.prefix):CreatorContactInfo")
        let owners = table.owners(of: key)
        #expect(owners.contains(.field("tag.contactEmail")))
        #expect(owners.contains(.field("tag.contactCity")))
        #expect(owners.contains(.readOnly))
        let prefix = XMPField.contactEmail.prefix
        #expect(table.properties.contains { $0.path == "\(prefix):CreatorContactInfo/\(prefix):CiEmailWork" && $0.valueType == .struct })
    }

    @Test func technicalAndProvenanceValuesAreReadOnly() {
        let table = XMPOwnership(claims: claims)
        for path in ["xmpDM:duration", "xmpDM:Tracks", "xmpDM:startTimecode", "xmpDM:altTimecode", "xmpDM:startTimeScale", "xmpDM:projectRef"] {
            #expect(table.owners(of: XMPPropertyKey(namespace: Self.dm, path: path)) == [.readOnly], "\(path)")
        }
        #expect(table.owners(of: XMPPropertyKey(namespace: "http://ns.adobe.com/xap/1.0/", path: "xmp:CreateDate")) == [.readOnly])
        #expect(table.owners(of: XMPPropertyKey(namespace: "http://ns.adobe.com/xap/1.0/", path: "xmp:MetadataDate")) == [.readOnly])
        #expect(table.owners(of: XMPPropertyKey(namespace: Self.dc, path: "dc:format")) == [.readOnly])
        for name in ["DateCreated", "DateTimeOriginal"] {
            #expect(table.owners(of: XMPPropertyKey(namespace: "http://ns.adobe.com/photoshop/1.0/", path: "photoshop:\(name)")) == [.readOnly], "\(name)")
        }
    }

    @Test func mirroredAndProductNamespacesAreReadOnlyWhole() {
        let table = XMPOwnership(claims: claims)
        #expect(table.owners(of: XMPPropertyKey(namespace: "http://ns.adobe.com/exif/1.0/", path: "exif:DateTimeOriginal")) == [.readOnly])
        #expect(table.owners(of: XMPPropertyKey(namespace: "http://ns.adobe.com/tiff/1.0/", path: "tiff:Make")) == [.readOnly])
        #expect(table.owners(of: XMPPropertyKey(namespace: "http://ns.adobe.com/xap/1.0/mm/", path: "xmpMM:History")) == [.readOnly])
        #expect(table.owners(of: XMPPropertyKey(namespace: "http://ns.adobe.com/creatorAtom/1.0/", path: "creatorAtom:macAtom")) == [.readOnly])
        #expect(table.owners(of: XMPPropertyKey(namespace: Self.product, path: "product:Develop")) == [.readOnly])
    }

    @Test func otherAppsNamespacesAreUnknown() {
        let table = XMPOwnership(claims: claims)
        #expect(table.owners(of: XMPPropertyKey(namespace: "http://ns.adobe.com/camera-raw-settings/1.0/", path: "crs:Exposure2012")) == [.unknown])
        #expect(table.owners(of: XMPPropertyKey(namespace: "http://www.metadataworkinggroup.com/schemas/regions/", path: "mwg-rs:Regions")) == [.unknown])
        #expect(!table.namespaces.contains { $0.prefix == "crs" })
    }

    /// A property a format's save takes from native metadata cannot be an `xmp` or `unknown` write,
    /// but a field that owns one keeps it.
    @Test func reconciledPropertiesBecomeReadOnlyUnlessAFieldOwnsThem() {
        let artist = XMPPropertyKey(namespace: Self.dm, path: "xmpDM:artist")
        let scene = XMPPropertyKey(namespace: Self.dm, path: "xmpDM:scene")
        let title = XMPPropertyKey(namespace: Self.dc, path: "dc:title")

        let table = XMPOwnership(claims: claims, reconciled: [artist, scene, title])
        #expect(table.owners(of: artist) == [.readOnly])
        #expect(table.owners(of: title) == [.field("tag.title")])
        #expect(XMPOwnership(claims: claims).owners(of: artist) == [.unknown])
    }

    /// A Production field's native copy only mirrors the packet, so a packet edit still writes it.
    @Test func aReconciledProductionFieldStaysXMP() {
        let scene = XMPPropertyKey(namespace: Self.dm, path: "xmpDM:scene")
        #expect(XMPOwnership(claims: claims, reconciled: [scene]).owners(of: scene) == [.xmp])

        let avi = XMPOwnership(claims: claims, url: URL(fileURLWithPath: "/tmp/a.avi"))
        #expect(avi.owners(of: XMPPropertyKey(namespace: Self.dm, path: "xmpDM:logComment")) == [.xmp])
    }

    /// A MOV lists the properties its save shares with the movie header and timecode track.
    @Test func aMOVsOwnersIncludeItsReconciledProperties() {
        let mov = XMPOwnership(claims: claims, url: URL(fileURLWithPath: "/tmp/a.mov"))
        #expect(!mov.reconciliationUnmeasured)

        let modify = XMPPropertyKey(namespace: "http://ns.adobe.com/xap/1.0/", path: "xmp:ModifyDate")
        #expect(mov.properties.contains { $0.key == modify && $0.owner == .readOnly })
        #expect(mov.owners(of: XMPPropertyKey(namespace: Self.dc, path: "dc:rights")) == [.readOnly])
    }

    /// AVI's RIFF INFO takes values no field models, which a packet edit must not write.
    @Test func anAVIsUnmodeledReconciledPropertiesAreReadOnly() {
        let artist = XMPPropertyKey(namespace: Self.dm, path: "xmpDM:artist")
        let source = XMPPropertyKey(namespace: Self.dc, path: "dc:source")
        let avi = XMPOwnership(claims: claims, url: URL(fileURLWithPath: "/tmp/a.avi"))
        let jpeg = XMPOwnership(claims: claims, url: URL(fileURLWithPath: "/tmp/a.jpg"))

        #expect(avi.owners(of: artist) == [.readOnly])
        #expect(avi.owners(of: source) == [.readOnly])
        #expect(jpeg.owners(of: artist) == [.unknown])
    }

    /// A reconciled format whose properties nobody measured says so rather than passing as complete.
    @Test func anUnmeasuredReconciledFormatSaysSo() {
        #expect(XMPOwnership(claims: claims, url: URL(fileURLWithPath: "/tmp/a.aif")).reconciliationUnmeasured)
        #expect(!XMPOwnership(claims: claims, url: URL(fileURLWithPath: "/tmp/a.mov")).reconciliationUnmeasured)
        #expect(!XMPOwnership(claims: claims, url: URL(fileURLWithPath: "/tmp/a.jpg")).reconciliationUnmeasured)
    }
}
