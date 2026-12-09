// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKMetadataImage

/// Who writes an XMP property, so an edit to the whole packet never fights the store that owns a
/// value.
public enum XMPPropertyOwner: Sendable, Hashable {
    /// A field the product writes by identifier; a packet edit to it is refused.
    case field(String)

    /// Lives only in XMP, so a packet edit writes it.
    case xmp

    /// Technical or provenance values, or a store the product does not let a packet edit reach.
    case readOnly

    /// A namespace the product does not model: another app's data, kept as found.
    case unknown

    /// `field:<identifier>`, `xmp`, `readOnly` or `unknown`.
    public var name: String {
        switch self {
        case let .field(identifier): "field:\(identifier)"
        case .xmp: "xmp"
        case .readOnly: "readOnly"
        case .unknown: "unknown"
        }
    }
}

/// The RDF form of a property's value.
public enum XMPValueType: String, Sendable, Hashable {
    case simple

    /// A simple value in ``XMPDate``'s form.
    case date
    case bag
    case seq
    case langAlt
    case `struct`
}

/// A namespace the ownership table models.
public struct XMPModeledNamespace: Sendable, Hashable {
    public let uri: String
    public let prefix: String

    /// Every property in it is read-only, listed or not.
    public let isReadOnly: Bool

    public init(uri: String, prefix: String, isReadOnly: Bool = false) {
        self.uri = uri
        self.prefix = prefix
        self.isReadOnly = isReadOnly
    }
}

/// One modeled property and its owner.
public struct XMPModeledProperty: Sendable, Hashable {
    /// The top-level property, which is what a packet diff reports.
    public let key: XMPPropertyKey

    /// The field's qualified name inside ``key`` when the property is one field of a struct.
    public let structField: String?

    public let valueType: XMPValueType

    public let owner: XMPPropertyOwner

    /// A field that also writes an `xmp`-owned property, for an assistant choosing a route.
    public let fieldHint: String?

    /// `prefix:Name`, or `prefix:Struct/prefix:Field` for a struct field.
    public var path: String {
        structField.map { "\(key.path)/\($0)" } ?? key.path
    }

    public var isReadOnly: Bool { owner == .readOnly }
}

/// What a product's own fields claim of XMP: the input ``XMPOwnership`` builds its table from.
public struct XMPFieldClaims: Sendable {
    /// The identifier of the field that writes each modeled ``XMPField``. A field missing here
    /// is read-only.
    public var fields: [XMPField: String]

    /// The field that also writes a Production property, which a packet edit may write too.
    public var productionHints: [XMPElement: String]

    /// Namespaces only the product writes, each read-only to a packet edit.
    public var productNamespaces: [XMPModeledNamespace]

    public init(
        fields: [XMPField: String] = [:],
        productionHints: [XMPElement: String] = [:],
        productNamespaces: [XMPModeledNamespace] = []
    ) {
        self.fields = fields
        self.productionHints = productionHints
        self.productNamespaces = productNamespaces.map { XMPModeledNamespace(uri: $0.uri, prefix: $0.prefix, isReadOnly: true) }
    }
}

/// The owner of every XMP property a product models, used both to describe a packet and to judge
/// an edit to one.
public struct XMPOwnership: Sendable {
    public let namespaces: [XMPModeledNamespace]
    public let properties: [XMPModeledProperty]

    /// Whether the file's format reconciles its packet with native metadata on save and which
    /// properties it reconciles has not been measured, so the table may list some as `xmp` or
    /// `unknown` that the save overwrites.
    public let reconciliationUnmeasured: Bool

    private let byKey: [XMPPropertyKey: [XMPModeledProperty]]
    private let readOnlyNamespaces: Set<String>

    /// - Parameter reconciled: properties a format's save takes from its native metadata. Each one
    ///   not owned by a field becomes read-only, except a Production field, whose native copy only
    ///   mirrors the packet.
    public init(claims: XMPFieldClaims, reconciled: Set<XMPPropertyKey> = [], reconciliationUnmeasured: Bool = false) {
        let modeled = Self.modeledProperties(claims: claims).map { property in
            guard reconciled.contains(property.key), !property.isFieldOwned, property.owner != .xmp else { return property }
            return property.with(owner: .readOnly)
        }

        let listed = Set(modeled.map(\.key))
        let unlisted = reconciled.subtracting(listed).sorted { ($0.namespace, $0.path) < ($1.namespace, $1.path) }
            .map { XMPModeledProperty(key: $0, structField: nil, valueType: .simple, owner: .readOnly, fieldHint: nil) }

        namespaces = Self.namespaces(claims: claims)
        properties = modeled + unlisted
        self.reconciliationUnmeasured = reconciliationUnmeasured
        byKey = Dictionary(grouping: properties, by: \.key)
        readOnlyNamespaces = Set(namespaces.filter(\.isReadOnly).map(\.uri))
    }

    /// The table for `url`'s format, with the properties its save reconciles.
    public init(claims: XMPFieldClaims, url: URL) {
        let reconciled = Self.reconciledProperties(url: url)
        self.init(claims: claims, reconciled: reconciled ?? [], reconciliationUnmeasured: reconciled == nil)
    }

    /// The owners of a top-level property: one per modeled struct field, else one.
    public func owners(of key: XMPPropertyKey) -> [XMPPropertyOwner] {
        if let listed = byKey[key] { return listed.map(\.owner) }
        return [readOnlyNamespaces.contains(key.namespace) ? .readOnly : .unknown]
    }

    // MARK: - Reconciled formats

    /// Measured per path extension: the properties a save shares with native metadata. Each was
    /// written into the packet alone and read back with the native tags beside it. AVI, WMV and
    /// SVG were measured on save only; their read is assumed to take the same properties.
    static let measuredReconciledProperties: [String: Set<XMPPropertyKey>] = {
        let dc = "http://purl.org/dc/elements/1.1/"
        let xmp = "http://ns.adobe.com/xap/1.0/"
        let dm = "http://ns.adobe.com/xmp/1.0/DynamicMedia/"
        let rights = "http://ns.adobe.com/xap/1.0/rights/"
        let photoshop = "http://ns.adobe.com/photoshop/1.0/"

        func keys(_ entries: [(String, String)]) -> Set<XMPPropertyKey> {
            Set(entries.map { XMPPropertyKey(namespace: $0.0, path: $0.1) })
        }

        // mvhd dates, tmcd timecodes and `cprt`.
        let mpeg4 = keys([
            (xmp, "xmp:CreateDate"), (xmp, "xmp:ModifyDate"),
            (dm, "xmpDM:startTimecode"), (dm, "xmpDM:altTimecode"), (dc, "dc:rights"),
        ])

        return [
            "mov": mpeg4, "mp4": mpeg4, "m4v": mpeg4,
            // Saved by `StillImageXMP`, which writes native tags only from modeled fields.
            "dng": [],
            "avi": keys([
                (dc, "dc:title"), (dc, "dc:rights"), (dc, "dc:source"), (dc, "dc:type"),
                (xmp, "xmp:CreatorTool"), (xmp, "xmp:CreateDate"), (photoshop, "photoshop:DateCreated"),
                (dm, "xmpDM:artist"), (dm, "xmpDM:engineer"), (dm, "xmpDM:genre"), (dm, "xmpDM:logComment"),
            ]),
            "wmv": keys([
                (dc, "dc:title"), (dc, "dc:creator"), (dc, "dc:rights"), (dc, "dc:description"),
                (rights, "xmpRights:WebStatement"), (xmp, "xmp:CreateDate"),
            ]),
            "svg": keys([(dc, "dc:title"), (dc, "dc:description")]),
        ]
    }()

    /// `[]` for a format the toolkit does not reconcile, `nil` for one it does whose properties
    /// are not measured.
    static func reconciledProperties(url: URL) -> Set<XMPPropertyKey>? {
        guard XMPContainerPolicy(url: url) == .reconciled else { return [] }
        return measuredReconciledProperties[url.pathExtension.lowercased()]
    }
}

extension XMPModeledProperty {
    var isFieldOwned: Bool {
        if case .field = owner { return true }
        return false
    }

    func with(owner: XMPPropertyOwner) -> XMPModeledProperty {
        XMPModeledProperty(key: key, structField: structField, valueType: valueType, owner: owner, fieldHint: fieldHint)
    }
}
