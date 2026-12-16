import Airgap
import Foundation
import Testing

#if compiler(>=6.2)
    @Suite(.serialized)
    struct AttachmentTests {
        /// Triggers a violation in warn mode so the test passes while `airgap-violations.json`
        /// is attached. `scripts/check-attachments.sh` runs this test with `--attachments-path`
        /// and validates the file written to disk, so the probe URL must stay in sync with it.
        @Test(.airgapped(mode: .warn))
        func attachmentProbe() async throws {
            let url = try #require(URL(string: "https://airgap-attachment-check.invalid/probe"))
            _ = try? await URLSession.shared.data(from: url)
            #expect(Airgap.violations.count == 1)
        }
    }
#endif
