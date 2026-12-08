// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import Foundation
import SPFKMetadataBase

extension MetaAudioFileDescription {
    /// Writes UCS category/subcategory/catID into the iXML USER slots of their concepts, with
    /// CATEGORYFULL derived from the first two. A nil value clears its slot. All-nil values on a
    /// file with no iXML are a no-op, so a reset creates no empty chunk; iXML that does not parse
    /// is left as it is.
    public mutating func syncUCSToIXML(category: String?, subCategory: String?, catID: String?) {
        let ucs = UCSUserFields(category: category, subCategory: subCategory, catID: catID)
        guard !ucs.isEmpty || iXMLMetadata != nil else { return }

        if iXMLMetadata == nil { iXMLMetadata = IXMLMetadata().xml }

        let categoryFull = category.flatMap { category in subCategory.map { "\(category)-\($0)" } }

        let values: [(concept: String, xmlTag: String, value: String?)] = [
            ("category", "CATEGORY", category),
            ("subcategory", "SUBCATEGORY", subCategory),
            ("catID", "CATID", catID),
            ("categoryFull", "CATEGORYFULL", categoryFull),
        ]

        apply(values.map {
            TagSyncChange(concept: $0.concept, slot: .user($0.xmlTag), before: nil, after: $0.value ?? "", kind: .resolve)
        })
    }
}
