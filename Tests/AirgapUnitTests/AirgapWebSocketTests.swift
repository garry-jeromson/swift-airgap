@testable import Airgap
import Foundation
import Testing

extension AllAirgapUnitTests {
    @Suite(.serialized)
    final class AirgapWebSocketTests {
        init() {
            resetAirgapState()
        }

        // MARK: - WebSocket interception

        @Test("WebSocket task produces violation") func webSocketTaskProducesViolation() throws {
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let task = try session.webSocketTask(with: #require(URL(string: "wss://example.com/ws-basic")))
            task.resume()

            // The swizzled resume() reports violations and cancels synchronously
            let matched = violations(matching: "example.com/ws-basic")
            #expect(matched.count == 1)
        }

        @Test("Non-TLS WebSocket task produces violation") func nonTLSWebSocketTaskProducesViolation() throws {
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let task = try session.webSocketTask(with: #require(URL(string: "ws://example.com/ws-nontls")))
            task.resume()

            let matched = violations(matching: "example.com/ws-nontls")
            #expect(matched.count == 1)
        }

        @Test("WebSocket violation contains URL and method") func webSocketViolationContainsURLAndMethod() throws {
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let task = try session.webSocketTask(with: #require(URL(string: "wss://example.com/chat")))
            task.resume()

            let matched = violations(matching: "example.com/chat")
            #expect(matched.count == 1)
            #expect(matched.first?.httpMethod == "GET")
        }

        @Test("WebSocket task not intercepted when inactive") func webSocketTaskNotInterceptedWhenInactive() throws {
            // Don't activate
            let session = URLSession(configuration: .default)
            let task = try session.webSocketTask(with: #require(URL(string: "wss://example.com/ws-inactive")))
            task.resume()

            let matched = violations(matching: "example.com/ws-inactive")
            #expect(matched.isEmpty)
        }

        @Test("WebSocket task respects allowRequest predicate") func webSocketTaskRespectsAllowRequest() throws {
            Airgap.allowRequest = { $0.url?.path == "/ws-allow-ok" }
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let okTask = try session.webSocketTask(with: #require(URL(string: "wss://example.com/ws-allow-ok")))
            okTask.resume()
            okTask.cancel()
            let okMatched = violations(matching: "ws-allow-ok")
            #expect(okMatched.isEmpty)

            let badTask = try session.webSocketTask(with: #require(URL(string: "wss://example.com/ws-allow-bad")))
            badTask.resume()
            let badMatched = violations(matching: "ws-allow-bad")
            #expect(badMatched.count == 1)
        }

        @Test("WebSocket task respects allowed hosts") func webSocketTaskRespectsAllowedHosts() throws {
            Airgap.allowedHosts = ["example.com"]
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let task = try session.webSocketTask(with: #require(URL(string: "wss://example.com/ws-allowed-host")))
            task.resume()

            let matched = violations(matching: "example.com/ws-allowed-host")
            #expect(matched.isEmpty, "Allowed host should not produce a violation")
        }

        @Test("WebSocket interception works with responseDelay set") func webSocketInterceptionWorksWithResponseDelay() throws {
            Airgap.responseDelay = 1.0
            Airgap.activate()
            // Clear any violations from prior tests whose delayed errors may still be in-flight
            Airgap.clearViolations()

            let session = URLSession(configuration: .default)
            let task = try session.webSocketTask(with: #require(URL(string: "wss://example.com/ws-delay")))
            task.resume()

            // WebSocket interception is synchronous in the resume swizzle (cancel + report),
            // so responseDelay should not affect it
            let matched = violations(matching: "example.com/ws-delay")
            #expect(matched.count == 1)
        }

        @Test("WebSocket task is cancelled after violation") func webSocketTaskIsCancelledAfterViolation() async throws {
            Airgap.activate()

            let session = URLSession(configuration: .default)
            let task = try session.webSocketTask(with: #require(URL(string: "wss://example.com/ws-cancel")))
            task.resume()

            // cancel() is called synchronously in the swizzled resume(), but the task
            // state transition is asynchronous — give the run loop a moment to process it.
            try await Task.sleep(for: .milliseconds(100))

            #expect(
                task.state == .canceling || task.state == .completed,
                "Task should be cancelled after violation, got state: \(task.state.rawValue)")
        }
    }
} // extension AllAirgapUnitTests
