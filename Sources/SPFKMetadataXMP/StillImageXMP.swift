// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import ImageIO
import SPFKBase
import SPFKMetadataImage

/// Writes a still's modeled XMP fields while keeping its containers consistent: on a JPEG, TIFF, DNG
/// or HEIF, a changed field reaches the IIM and EXIF tags already holding it, and nothing else in
/// the file changes. The packet is edited by the toolkit, so everything it holds besides the
/// changed fields is kept.
///
/// Any other still goes to ``ImageXMP/writeMetadata(_:clearing:url:)``.
public enum StillImageXMP {
    /// Writes the fields of `metadata` that differ from what ``ImageXMP/readMetadata(from:)`` shows,
    /// and removes those in `clearing` the file holds. A caller holding every field was shown that
    /// view, so a field it did not change is left as each container has it.
    public static func writeMetadata(_ metadata: XMPMetadata, clearing: Set<XMPField>, url: URL) throws {
        guard ImageXMP.keptContainerFormat(url: url) != nil else {
            try ImageXMP.writeMetadata(metadata, clearing: clearing, url: url)
            return
        }

        let containers: StillImageContainers
        do {
            containers = try StillImageContainers(url: url)
        } catch {
            Log.error("Writing \(url.lastPathComponent) through ImageIO, as its containers can't be read: \(error)")
            try ImageXMP.writeMetadata(metadata, clearing: clearing, url: url)
            return
        }

        let shown = try ImageXMP.readMetadata(from: url)
        let changed = XMPField.allCases.filter { field in
            clearing.contains(field) ? shown[field].isNotEmpty : metadata[field].isNotEmpty && metadata[field] != shown[field]
        }

        guard changed.isNotEmpty else { return }

        var edit = XMPMetadata()
        for field in changed where !clearing.contains(field) {
            edit[field] = metadata[field]
        }

        let packet = try currentPacket(containers)
        var writes = zip(XMPField.allCases, VideoXMP.propertyWrites(for: edit)).filter { changed.contains($0.0) }.map(\.1)

        if changed.contains(.headline), let packet, try holdsHeadlineMirror(packet) {
            let value = edit[.headline].first
            writes.append(value.map { .simple(namespace: headlineMirrorNamespace, name: "Headline", value: $0) }
                ?? .removal(namespace: headlineMirrorNamespace, name: "Headline"))
        }

        var mirrored: [XMPField: [String]] = [:]
        for field in changed {
            mirrored[field] = edit[field]
        }

        try write(writes, onto: packet, containers: containers, mirrored: mirrored, url: url)
    }

    /// A raw packet edit on a JPEG, TIFF, DNG or HEIF: the top-level properties differing between
    /// `baseline` and `edited` are applied to the file's own packet by the toolkit, and each modeled
    /// field that changes is set in the IIM and EXIF copies already holding it.
    public static func applyChanges(from baseline: String?, to edited: String, url: URL) throws {
        let containers = try StillImageContainers(url: url)
        let current = try currentPacket(containers)
        let merged = try XMP.merging(changesFrom: baseline, to: edited, onto: current)

        let before = current.flatMap { ImageXMP.readMetadata(fromPacket: $0) } ?? XMPMetadata()
        let after = try merged.map {
            guard let metadata = ImageXMP.readMetadata(fromPacket: $0) else {
                throw XMPReadError.readFailed("The edited packet can't be read")
            }
            return metadata
        } ?? XMPMetadata()

        var mirrored: [XMPField: [String]] = [:]
        for field in XMPField.allCases where after[field] != before[field] {
            mirrored[field] = after[field]
        }

        try store(merged ?? "", containers: containers, mirrored: mirrored, url: url)
    }

    /// `values` set in the file's packet by the toolkit, with no IIM or EXIF copy: `nil` removes a
    /// property.
    static func writeProperties(namespace: String, values: [String: String?], url: URL) throws {
        let containers = try StillImageContainers(url: url)

        let writes = values.sorted { $0.key < $1.key }.map { name, value in
            value.map { XMPPropertyWrite.simple(namespace: namespace, name: name, value: $0) }
                ?? .removal(namespace: namespace, name: name)
        }

        try write(writes, onto: currentPacket(containers), containers: containers, mirrored: [:], url: url)
    }

    /// The file's whole packet: a JPEG's extended packet merged into its standard one.
    private static func currentPacket(_ containers: StillImageContainers) throws -> String? {
        guard let packet = try containers.xmpPacket.flatMap({ try holdsProperties($0) ? $0 : nil }) else { return nil }
        guard let extended = containers.extendedXMP else { return packet }

        return try XMP.mergingJPEGExtension(extended, into: packet)
    }

    private static func write(
        _ writes: [XMPPropertyWrite],
        onto packet: String?,
        containers: StillImageContainers,
        mirrored: [XMPField: [String]],
        url: URL
    ) throws {
        try store(XMP.applying(writes, toPacket: packet), containers: containers, mirrored: mirrored, url: url)
    }

    /// Stores `edited` as the file's packet, an empty one removing it.
    private static func store(
        _ edited: String,
        containers: StillImageContainers,
        mirrored: [XMPField: [String]],
        url: URL
    ) throws {
        guard !edited.isEmpty else {
            try ImageXMP.writeContainers(packet: nil, mirrored: mirrored, url: url)
            return
        }

        // A JPEG holds 64 KB of XMP per segment; the toolkit moves what does not fit to an extension.
        if containers.format == .jpeg, containers.extendedXMP != nil || edited.utf8.count > jpegStandardPacketLimit {
            let packaged = try XMP.packagedForJPEG(edited)
            try ImageXMP.writeContainers(packet: packaged.standard, extended: packaged.extended, mirrored: mirrored, url: url)
        } else {
            try ImageXMP.writeContainers(packet: edited, mirrored: mirrored, url: url)
        }
    }

    /// An APP1 payload's limit less the XMP namespace prefix that starts it.
    private static let jpegStandardPacketLimit = 65502

    /// ImageIO's IPTC Extension `Headline`, which ImageIO reads `photoshop:Headline` back from on
    /// HEIF and TIFF, and keeps where an earlier ImageIO write left it.
    private static let headlineMirrorNamespace = kCGImageMetadataNamespaceIPTCExtension as String

    private static func holdsHeadlineMirror(_ packet: String) throws -> Bool {
        try XMP.getProperties([XMPPropertyRead(namespace: headlineMirrorNamespace, name: "Headline", isArray: false)], inPacket: packet)
            .first?.isNotEmpty == true
    }

    /// Whether a packet holds any property. ImageIO leaves a bare `rdf:Description` in a HEIF whose
    /// fields were all cleared, which the toolkit refuses as holding no XMP.
    private static func holdsProperties(_ packet: String) throws -> Bool {
        let document: XMLDocument
        do {
            document = try XMLDocument(data: Data(packet.utf8))
        } catch {
            // The toolkit reports what is wrong with it.
            return true
        }

        let descriptions = try document.nodes(forXPath: "//*[local-name()='Description']").compactMap { $0 as? XMLElement }
        return descriptions.contains { description in
            (description.children ?? []).contains { $0.kind == .element }
                || (description.attributes ?? []).contains { $0.localName != "about" }
        }
    }
}
