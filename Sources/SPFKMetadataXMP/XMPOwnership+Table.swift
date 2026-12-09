// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import ImageIO
import SPFKMetadataImage

extension XMPOwnership {
    private static let dynamicMedia = XMPModeledNamespace(uri: "http://ns.adobe.com/xmp/1.0/DynamicMedia/", prefix: "xmpDM")
    private static let xmpBasic = XMPModeledNamespace(uri: kCGImageMetadataNamespaceXMPBasic as String, prefix: kCGImageMetadataPrefixXMPBasic as String)
    private static let photoshop = XMPModeledNamespace(uri: kCGImageMetadataNamespacePhotoshop as String, prefix: kCGImageMetadataPrefixPhotoshop as String)
    private static let dublinCore = XMPModeledNamespace(uri: kCGImageMetadataNamespaceDublinCore as String, prefix: kCGImageMetadataPrefixDublinCore as String)

    /// Native mirrors and provenance, every property read-only.
    private static let readOnlyNamespaces: [XMPModeledNamespace] = [
        XMPModeledNamespace(uri: "http://ns.adobe.com/xap/1.0/mm/", prefix: "xmpMM", isReadOnly: true),
        XMPModeledNamespace(uri: kCGImageMetadataNamespaceExif as String, prefix: kCGImageMetadataPrefixExif as String, isReadOnly: true),
        XMPModeledNamespace(uri: kCGImageMetadataNamespaceExifAux as String, prefix: kCGImageMetadataPrefixExifAux as String, isReadOnly: true),
        XMPModeledNamespace(uri: kCGImageMetadataNamespaceExifEX as String, prefix: kCGImageMetadataPrefixExifEX as String, isReadOnly: true),
        XMPModeledNamespace(uri: kCGImageMetadataNamespaceTIFF as String, prefix: kCGImageMetadataPrefixTIFF as String, isReadOnly: true),
        XMPModeledNamespace(uri: "http://ns.adobe.com/creatorAtom/1.0/", prefix: "creatorAtom", isReadOnly: true),
    ]

    /// Technical and timing `xmpDM` properties, by value type.
    private static let readOnlyDynamicMedia: [(name: String, type: XMPValueType)] = [
        (XMPElement.duration.rawValue, .struct),
        (XMPElement.tracks.rawValue, .bag),
        (XMPElement.markers.rawValue, .seq),
        (XMPElement.videoFrameRate.rawValue, .simple),
        (XMPElement.videoFrameSize.rawValue, .struct),
        (XMPElement.videoFieldOrder.rawValue, .simple),
        (XMPElement.audioSampleRate.rawValue, .simple),
        (XMPElement.audioChannelType.rawValue, .simple),
        (XMPElement.startTimecode.rawValue, .struct),
        (XMPElement.altTimecode.rawValue, .struct),
        (XMPElement.startTimeScale.rawValue, .simple),
        (XMPElement.startTimeSampleSize.rawValue, .simple),
        ("xmpDM:projectRef", .struct),
    ]

    /// Dates, tools and formats the file or its writer set.
    private static let readOnlyProvenance: [(namespace: XMPModeledNamespace, name: String, type: XMPValueType)] = [
        (xmpBasic, "CreateDate", .date),
        (xmpBasic, "ModifyDate", .date),
        (xmpBasic, "MetadataDate", .date),
        (xmpBasic, "CreatorTool", .simple),
        (photoshop, "DateCreated", .date),
        (photoshop, "DateTimeOriginal", .date),
        (dublinCore, "format", .simple),
    ]

    static func namespaces(claims: XMPFieldClaims) -> [XMPModeledNamespace] {
        var seen = Set<String>()
        var namespaces: [XMPModeledNamespace] = []

        for field in XMPField.allCases where seen.insert(field.namespace).inserted {
            namespaces.append(XMPModeledNamespace(uri: field.namespace, prefix: field.prefix))
        }

        for namespace in readOnlyNamespaces + claims.productNamespaces where seen.insert(namespace.uri).inserted {
            namespaces.append(namespace)
        }

        return namespaces
    }

    static func modeledProperties(claims: XMPFieldClaims) -> [XMPModeledProperty] {
        let fields = XMPField.allCases.map { field in
            let topLevel = field.structName.map { "\(field.prefix):\($0)" } ?? "\(field.prefix):\(field.localName)"

            return XMPModeledProperty(
                key: XMPPropertyKey(namespace: field.namespace, path: topLevel),
                structField: field.isStructField ? "\(field.prefix):\(field.localName)" : nil,
                valueType: valueType(of: field.shape),
                owner: claims.fields[field].map { .field($0) } ?? .readOnly,
                fieldHint: nil
            )
        }

        let production = XMPEdit.productionElements.map { element in
            XMPModeledProperty(
                key: XMPPropertyKey(namespace: dynamicMedia.uri, path: element.rawValue),
                structField: nil,
                valueType: XMPEdit.productionDateElements.contains(element) ? .date : .simple,
                owner: .xmp,
                fieldHint: claims.productionHints[element]
            )
        }

        let dynamicMediaReadOnly = readOnlyDynamicMedia.map {
            XMPModeledProperty(
                key: XMPPropertyKey(namespace: dynamicMedia.uri, path: $0.name),
                structField: nil, valueType: $0.type, owner: .readOnly, fieldHint: nil
            )
        }

        let provenance = readOnlyProvenance.map {
            XMPModeledProperty(
                key: XMPPropertyKey(namespace: $0.namespace.uri, path: "\($0.namespace.prefix):\($0.name)"),
                structField: nil, valueType: $0.type, owner: .readOnly, fieldHint: nil
            )
        }

        return fields + production + dynamicMediaReadOnly + provenance
    }

    private static func valueType(of shape: XMPField.Shape) -> XMPValueType {
        switch shape {
        case .text, .integer, .bool: .simple
        case .langAlt: .langAlt
        case .bag: .bag
        case .seq: .seq
        case .struct: .struct
        }
    }
}
