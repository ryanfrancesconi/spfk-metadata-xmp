import Foundation
import SPFKMetadataXMP
import Testing

struct LifecycleTests {
    /// The toolkit starts at its first use, which in a full run can be another test's.
    @Test func aFirstUseInitializesTheToolkit() throws {
        _ = try XMP.applying([], toPacket: nil)
        #expect(XMP.shared.isInitialized)
        // Do NOT call terminate() here - it races with any concurrent XMP test.
        // SXMPFiles::Terminate() zeroes the format handler table while another
        // thread may be inside OpenFile(), causing a null-pointer crash.
    }
}
