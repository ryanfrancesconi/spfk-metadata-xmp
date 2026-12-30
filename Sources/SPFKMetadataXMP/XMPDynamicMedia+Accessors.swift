// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKBase
import SPFKXML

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

    /// The packet with any edited fields applied, everything else kept: comments, processing
    /// instructions and layout included. The text it was read from while nothing is edited.
    public var xml: String {
        var document: MarkupDocument

        do {
            document = try MarkupDocument(xml: source)
        } catch {
            Log.error("XMP packet no longer parses, returning it unedited:", error)
            return source
        }

        guard let description = document.root[.rdf]?[.description] else {
            if productionValues.isNotEmpty {
                Log.error("Failed to find RDF description; edited fields are not in the packet")
            }
            return source
        }

        let stored = Self.productionValues(in: description)
        let edited = XMPEdit.productionElements.filter { productionValues[$0] != stored[$0] }
        guard edited.isNotEmpty else { return source }

        document.root.updateFirst(XMPElement.rdf.rawValue) { rdf in
            rdf.updateFirst(XMPElement.description.rawValue) { description in
                for element in edited {
                    Self.write(productionValues[element], for: element, to: &description)
                }
            }
        }

        return document.serialized
    }

    static func productionValues(in desc: MarkupElement) -> [XMPElement: String] {
        XMPEdit.productionElements.reduce(into: [:]) { $0[$1] = desc.value(for: $1) }
    }

    /// The value of one of ``XMPEdit/productionElements``.
    func value(for element: XMPElement) -> String? {
        productionValues[element]
    }

    private mutating func setValue(_ value: String?, for element: XMPElement) {
        productionValues[element] = value?.isEmpty == true ? nil : value
    }

    private static func write(_ value: String?, for element: XMPElement, to description: inout MarkupElement) {
        // The attribute form would otherwise shadow a clear or survive as a second copy beside the child.
        description.attributes[element.rawValue] = nil

        if let value {
            description.updateOrAdd(element.rawValue) { $0.text = value }
        } else {
            description.removeAll(named: element.rawValue)
        }
    }
}
