// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKMetadataImage
import SPFKMetadataXMP
import Testing

/// A whole-packet edit is judged against the owner of every property it changes.
@Suite
struct XMPPacketReviewTests {
    static let dc = "http://purl.org/dc/elements/1.1/"
    static let dm = "http://ns.adobe.com/xmp/1.0/DynamicMedia/"
    static let crs = "http://ns.adobe.com/camera-raw-settings/1.0/"
    static let mm = "http://ns.adobe.com/xap/1.0/mm/"

    let ownership = XMPOwnership(
        claims: XMPFieldClaims(
            fields: [.title: "tag.title", .creators: "tag.creator", .contactEmail: "tag.contactEmail"],
            productionHints: [.scene: "xmp.xmpDM:scene"]
        )
    )

    func packet(_ writes: [XMPPropertyWrite]) throws -> String {
        try XMP.applying(writes, toPacket: nil)
    }

    var current: String {
        get throws {
            try packet([
                .localized(namespace: Self.dc, name: "title", value: "Title"),
                .array(namespace: Self.dc, name: "creator", values: ["Ann"], isOrdered: true),
                .simple(namespace: Self.dm, name: "scene", value: "1"),
                .simple(namespace: Self.crs, name: "Exposure2012", value: "+0.5"),
                .simple(namespace: Self.crs, name: "Contrast2012", value: "10"),
                .simple(namespace: Self.mm, name: "DocumentID", value: "doc"),
            ])
        }
    }

    func edited(_ writes: [XMPPropertyWrite]) throws -> String {
        try XMP.applying(writes, toPacket: try current)
    }

    @Test func anXMPOwnedChangeIsAcceptedAndOtherAppsDataCounted() throws {
        let review = try XMPPacketReview(current: try current, edited: try edited([.simple(namespace: Self.dm, name: "shotLocation", value: "Dock")]), ownership: ownership)
        #expect(review.isAccepted)
        #expect(review.changed == ["xmpDM:shotLocation"])
        #expect(review.preservedUnknown == 2)
    }

    @Test func aFieldOwnedChangeIsRefusedNamingTheField() throws {
        let review = try XMPPacketReview(current: try current, edited: try edited([.localized(namespace: Self.dc, name: "title", value: "New")]), ownership: ownership)
        #expect(review.refused == [.init(property: "dc:title", reason: "written by the field tag.title; use set_fields")])
        #expect(review.changed.isEmpty)
    }

    @Test func aReadOnlyChangeIsRefused() throws {
        let review = try XMPPacketReview(current: try current, edited: try edited([.simple(namespace: Self.mm, name: "DocumentID", value: "other")]), ownership: ownership)
        #expect(review.refused.map(\.property) == ["xmpMM:DocumentID"])
        #expect(review.refused.first?.reason == "read-only")
    }

    /// A still saving only the Production fields refuses everything else, even another app's data.
    @Test func productionFieldsOnlyRefusesAnythingElse() throws {
        let edited = try edited([
            .array(namespace: Self.dc, name: "creator", values: ["Bob"], isOrdered: true),
            .simple(namespace: Self.dm, name: "scene", value: "2"),
            .simple(namespace: Self.crs, name: "Exposure2012", value: "+1.0"),
        ])

        let review = try XMPPacketReview(current: try current, edited: edited, ownership: ownership, productionFieldsOnly: true)
        #expect(Set(review.refused.map(\.property)) == ["dc:creator", "crs:Exposure2012"])
        #expect(review.changed == ["xmpDM:scene"])

        let scene = try XMPPacketReview(current: try current, edited: try self.edited([.simple(namespace: Self.dm, name: "scene", value: "2")]), ownership: ownership, productionFieldsOnly: true)
        #expect(scene.isAccepted)
    }

    /// On a still saving only the Production fields, a field-owned change still names its field.
    @Test func productionFieldsOnlyNamesTheOwningField() throws {
        let edited = try edited([
            .localized(namespace: Self.dc, name: "title", value: "New"),
            .simple(namespace: Self.crs, name: "Exposure2012", value: "+1.0"),
        ])

        let review = try XMPPacketReview(current: try current, edited: edited, ownership: ownership, productionFieldsOnly: true)
        let reasons = Dictionary(uniqueKeysWithValues: review.refused.map { ($0.property, $0.reason) })
        #expect(reasons["dc:title"] == "written by the field tag.title; use set_fields")
        #expect(reasons["crs:Exposure2012"]?.hasPrefix("this file saves only the six Production fields") == true)
    }

    @Test func removingAnotherAppsPropertyNeedsAllowRemoving() throws {
        let edited = try edited([.removal(namespace: Self.crs, name: "Contrast2012"), .simple(namespace: Self.crs, name: "Exposure2012", value: "+1.0")])

        let refused = try XMPPacketReview(current: try current, edited: edited, ownership: ownership)
        #expect(refused.refused.map(\.property) == ["crs:Contrast2012"])
        #expect(refused.changed == ["crs:Exposure2012"])

        let allowed = try XMPPacketReview(current: try current, edited: edited, ownership: ownership, allowRemoving: ["crs:Contrast2012"])
        #expect(allowed.isAccepted)
        #expect(Set(allowed.changed) == ["crs:Contrast2012", "crs:Exposure2012"])
    }

    /// One struct holds fields of different owners; only the changed one answers.
    @Test func aStructAnswersForTheFieldThatChanged() throws {
        let prefix = XMPField.contactEmail.prefix
        let namespace = XMPField.contactEmail.namespace
        let withContact = try XMP.applying([
            .structField(namespace: namespace, structName: "CreatorContactInfo", name: "CiEmailWork", value: "a@b.c"),
            .structField(namespace: namespace, structName: "CreatorContactInfo", name: "CiAdrCity", value: "Lisbon"),
        ], toPacket: nil)

        let email = try XMP.applying([.structField(namespace: namespace, structName: "CreatorContactInfo", name: "CiEmailWork", value: "x@y.z")], toPacket: withContact)
        let review = try XMPPacketReview(current: withContact, edited: email, ownership: ownership)
        #expect(review.refused == [.init(property: "\(prefix):CreatorContactInfo/\(prefix):CiEmailWork", reason: "written by the field tag.contactEmail; use set_fields")])

        let city = try XMP.applying([.structField(namespace: namespace, structName: "CreatorContactInfo", name: "CiAdrCity", value: "Porto")], toPacket: withContact)
        #expect(try XMPPacketReview(current: withContact, edited: city, ownership: ownership).refused.first?.reason == "read-only")
    }

    /// Shot Date takes an XMP date, on every capability.
    @Test(arguments: [false, true])
    func aShotDateMustBeAnXMPDate(productionFieldsOnly: Bool) throws {
        let refused = try XMPPacketReview(
            current: try current,
            edited: try edited([.simple(namespace: Self.dm, name: "shotDate", value: "March 3")]),
            ownership: ownership,
            productionFieldsOnly: productionFieldsOnly
        )
        #expect(refused.refused.map(\.property) == ["xmpDM:shotDate"])
        #expect(refused.refused.first?.reason.contains("YYYY-MM-DD") == true, "\(refused.refused)")

        let accepted = try XMPPacketReview(
            current: try current,
            edited: try edited([.simple(namespace: Self.dm, name: "shotDate", value: "2026-07-13T20:16:10-07:00")]),
            ownership: ownership,
            productionFieldsOnly: productionFieldsOnly
        )
        #expect(accepted.isAccepted, "\(accepted.refused)")
        #expect(accepted.changed == ["xmpDM:shotDate"])
    }

    @Test func aFileWithoutAPacketTakesANewOne() throws {
        let edited = try packet([.simple(namespace: Self.dm, name: "scene", value: "7")])
        let review = try XMPPacketReview(current: "", edited: edited, ownership: ownership)
        #expect(review.isAccepted)
        #expect(review.changed == ["xmpDM:scene"])
    }
}
