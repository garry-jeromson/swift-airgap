@testable import Airgap
import Foundation
import Testing

extension AllAirgapUnitTests {
    @Suite(.serialized)
    final class AirgapStreamTaskTests {
        init() {
            resetAirgapState()
        }

        @Test("Stream task produces violation") func streamTaskProducesViolation() {
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let task = session.streamTask(withHostName: "stream-basic.example.com", port: 443)
            task.resume()

            let matched = violations(matching: "stream-basic.example.com")
            #expect(matched.count == 1)
            let method = matched.first?.httpMethod
            #expect(method == "STREAM")
        }

        @Test("Stream task violation contains host and port") func streamTaskViolationContainsHostAndPort() {
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let task = session.streamTask(withHostName: "stream-port.example.com", port: 8443)
            task.resume()

            let matched = violations(matching: "stream-port.example.com")
            let url = matched.first?.url ?? ""
            let hasPort = url.contains(":8443")
            #expect(hasPort)
        }

        @Test("Stream task not intercepted when inactive") func streamTaskNotInterceptedWhenInactive() {
            let session = URLSession(configuration: .default)
            let task = session.streamTask(withHostName: "stream-inactive.example.com", port: 443)
            task.resume()
            task.cancel()

            let matched = violations(matching: "stream-inactive.example.com")
            #expect(matched.isEmpty)
        }

        @Test("Stream task respects allowed hosts") func streamTaskRespectsAllowedHosts() {
            Airgap.allowedHosts = ["stream-allowed.example.com"]
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let okTask = session.streamTask(withHostName: "stream-allowed.example.com", port: 443)
            okTask.resume()
            okTask.cancel()
            let okMatched = violations(matching: "stream-allowed.example.com")
            #expect(okMatched.isEmpty)

            let badTask = session.streamTask(withHostName: "stream-blocked.example.com", port: 443)
            badTask.resume()
            let badMatched = violations(matching: "stream-blocked.example.com")
            #expect(badMatched.count == 1)
        }

        @Test("Stream task respects allowRequest predicate") func streamTaskRespectsAllowRequest() {
            Airgap.allowRequest = { $0.url?.host == "stream-predicate-ok.example.com" }
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let okTask = session.streamTask(withHostName: "stream-predicate-ok.example.com", port: 443)
            okTask.resume()
            okTask.cancel()
            let okMatched = violations(matching: "stream-predicate-ok.example.com")
            #expect(okMatched.isEmpty)

            let badTask = session.streamTask(withHostName: "stream-predicate-bad.example.com", port: 443)
            badTask.resume()
            let badMatched = violations(matching: "stream-predicate-bad.example.com")
            #expect(badMatched.count == 1)
        }

        @Test("Stream task is cancelled after violation") func streamTaskIsCancelledAfterViolation() async throws {
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let task = session.streamTask(withHostName: "stream-cancel.example.com", port: 443)
            task.resume()

            try await Task.sleep(for: .milliseconds(100))

            let cancelled = task.state == .canceling || task.state == .completed
            #expect(cancelled)
        }
    }
} // extension AllAirgapUnitTests
