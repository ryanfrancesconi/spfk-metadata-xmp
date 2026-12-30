// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import AEXML
import Foundation
import SPFKBase

// MARK: - Editable xmpDM fields

extension XMPDynamicMedia {
    /// Scene identifier, e.g. "INT. KITCHEN - DAY".
    public var scene: String? {
        get { productionValues[.scene] }
        set { setValue(newValue, for: .scene) }
    }

    /// Camera angle, e.g. "Wide Shot", "Close-Up".
    public var cameraAngle: String? {
        get { productionValues[.cameraAngle] }
        set { setValue(newValue, for: .cameraAngle) }
    }

    /// Free-form log/continuity comment.
    public var logComment: String? {
        get { productionValues[.logComment] }
        set { setValue(newValue, for: .logComment) }
    }

    /// Camera model used to shoot the footage.
    public var cameraModel: String? {
        get { productionValues[.cameraModel] }
        set { setValue(newValue, for: .cameraModel) }
    }

    /// User-correctable shot date, distinct from the file's native QuickTime creation date.
    public var shotDate: String? {
        get { productionValues[.shotDate] }
        set { setValue(newValue, for: .shotDate) }
    }

    /// User-correctable shot location, distinct from the file's native QuickTime GPS location.
    public var shotLocation: String? {
        get { productionValues[.shotLocation] }
        set { setValue(newValue, for: .shotLocation) }
    }

    /// The packet re-serialized with any edited fields applied. Everything this type doesn't model
    /// is kept.
    public var xml: String {
        let doc: AEXMLDocument

        do {
            doc = try AEXMLDocument(xml: source)
        } catch {
            Log.error("XMP packet no longer parses, returning it unedited:", error)
            return source
        }

        guard let desc = doc.root[.rdf]?[.description] else {
            if productionValues.isNotEmpty {
                Log.error("Failed to find RDF description; edited fields are not in the packet")
            }
            return doc.xml
        }

        let stored = Self.productionValues(in: desc)

        for element in XMPEdit.productionElements where productionValues[element] != stored[element] {
            Self.write(productionValues[element], for: element, to: desc)
        }

        return doc.xml
    }

    static func productionValues(in desc: AEXMLElement) -> [XMPElement: String] {
        XMPEdit.productionElements.reduce(into: [:]) { $0[$1] = desc.value(for: $1) }
    }

    /// The value of one of ``XMPEdit/productionElements``.
    func value(for element: XMPElement) -> String? {
        productionValues[element]
    }

    private mutating func setValue(_ value: String?, for element: XMPElement) {
        productionValues[element] = value?.isEmpty == true ? nil : value
    }

    private static func write(_ value: String?, for element: XMPElement, to desc: AEXMLElement) {
        // The attribute form would otherwise shadow a clear or survive as a second copy beside the child.
        desc.attributes[element.rawValue] = nil

        guard let value else {
            desc[element]?.removeFromParent()
            return
        }

        if let existing = desc[element] {
            existing.value = value
        } else {
            desc.addChild(name: element.rawValue, value: value)
        }
    }
}
