import Foundation
@testable import SPFKMetadataXMP
import SPFKXML
import Testing

@Suite("XMPElement")
struct XMPElementTests {
    @Test("MarkupElement subscript returns element when present")
    func subscriptPresent() throws {
        let xml = """
        <root>
            <xmpDM:name>TestName</xmpDM:name>
        </root>
        """
        let doc = try MarkupDocument(xml: xml)
        let result = doc.root[XMPElement.name]
        #expect(result != nil)
        #expect(result?.text == "TestName")
    }

    @Test("MarkupElement subscript returns nil when absent")
    func subscriptAbsent() throws {
        let xml = "<root><other>value</other></root>"
        let doc = try MarkupDocument(xml: xml)
        let result = doc.root[XMPElement.name]
        #expect(result == nil)
    }
}
