// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

#include "XMPLifecycleCXX.hpp"
#include "XMPUtil.hpp"

using namespace std;

XMP_OptionBits XMPUtil::existingArrayForm(const SXMPMeta& meta, const XMPPropertyWrite& property) {
    XMP_OptionBits options = 0;
    if (!meta.GetProperty(property.ns.c_str(), property.propName.c_str(), nullptr, &options)) {
        return kXMP_PropArrayIsUnordered;
    }

    if (!XMP_PropIsArray(options)) {
        throw XMP_Error(kXMPErr_BadParam, "The property is not an array, so a list of values would change its form");
    }

    // An alternative, language alternatives included, has no list form to keep.
    if (XMP_ArrayIsAlternate(options)) {
        throw XMP_Error(kXMPErr_BadParam, "The property is an rdf:Alt, so a list of values would change its form");
    }

    return XMP_ArrayIsOrdered(options) ? kXMP_PropArrayIsOrdered : kXMP_PropArrayIsUnordered;
}

void XMPUtil::applyPropertyWrite(SXMPMeta& meta, const XMPPropertyWrite& property) {
    const char* ns = property.ns.c_str();
    const char* name = property.propName.c_str();

    if (!property.structName.empty()) {
        const char* structName = property.structName.c_str();

        if (property.isRemoval) {
            meta.DeleteStructField(ns, structName, ns, name);

            // A struct read from a packet stays, empty, once its last field is gone.
            XMP_OptionBits options = 0;
            if (meta.GetProperty(ns, structName, nullptr, &options) && XMP_PropIsStruct(options)) {
                SXMPIterator fields(meta, ns, structName, kXMP_IterJustChildren);
                if (!fields.Next()) meta.DeleteProperty(ns, structName);
            }
        } else if (!property.values.empty()) {
            meta.SetStructField(ns, structName, ns, name, property.values[0].c_str());
        }
        return;
    }

    if (property.isRemoval) {
        // Deleting a property that is not present is a no-op, not an error -- clearing an
        // already-empty field is the ordinary case.
        meta.DeleteProperty(ns, name);
    } else if (property.isArray) {
        const XMP_OptionBits arrayForm = property.keepsExistingForm
            ? existingArrayForm(meta, property)
            : (property.isOrdered ? kXMP_PropArrayIsOrdered : kXMP_PropArrayIsUnordered);
        meta.DeleteProperty(ns, name);
        // Created even with no items, so an empty array is present rather than absent.
        meta.SetProperty(ns, name, nullptr, arrayForm);
        for (const auto& value : property.values) {
            meta.AppendArrayItem(ns, name, arrayForm, value.c_str());
        }
    } else if (!property.values.empty()) {
        XMPUtil::setScalarProperty(meta, property.ns, property.propName, property.values[0], property.isLocalized);
    }
}
