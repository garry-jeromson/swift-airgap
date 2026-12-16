@testable import Airgap
import Foundation
import Testing

private final class WarningFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    var value: Bool {
        lock.withLock { flag }
    }

    func set() {
        lock.withLock { flag = true }
    }
}

private final class LocationRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [SourceLocation] = []
    var values: [SourceLocation] {
        lock.withLock { items }
    }

    func record(_ location: SourceLocation?) {
        guard let location else { return }
        lock.withLock { items.append(location) }
    }
}

private final class MessageRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String] = []
    var values: [String] {
        lock.withLock { items }
    }

    func record(_ message: String) {
        lock.withLock { items.append(message) }
    }
}

extension AllAirgapUnitTests {
    @Suite(.serialized)
    final class AirgapScopedTests {
        private let capture = ViolationCapture()

        init() {
            resetAirgapState(capture: capture)
        }

        @Test("scoped activates and deactivates") func scopedActivatesAndDeactivates() async {
            #expect(!Airgap.isActive)

            await Airgap.scoped {
                #expect(Airgap.isActive)
            }

            #expect(!Airgap.isActive)
        }

        @Test("scoped restores mode") func scopedRestoresMode() async {
            Airgap.mode = .fail

            await Airgap.scoped(mode: .warn) {
                #expect(Airgap.mode == .warn)
            }

            #expect(Airgap.mode == .fail)
        }

        @Test("scoped merges allowed hosts") func scopedMergesAllowedHosts() async {
            Airgap.allowedHosts = ["existing.com"]

            await Airgap.scoped(allowedHosts: ["extra.com"]) {
                #expect(Airgap.allowedHosts.contains("extra.com"))
            }

            #expect(Airgap.allowedHosts == ["existing.com"], "Allowed hosts should be restored after scoped block")
        }

        @Test("scoped restores error code") func scopedRestoresErrorCode() async {
            Airgap.errorCode = NSURLErrorTimedOut

            await Airgap.scoped {
                // configureFromEnvironment resets errorCode
            }

            #expect(Airgap.errorCode == NSURLErrorTimedOut, "Error code should be restored after scoped block")
        }

        @Test("scoped restores response delay") func scopedRestoresResponseDelay() async {
            Airgap.responseDelay = 1.5

            await Airgap.scoped {
                // configureFromEnvironment does not reset responseDelay
            }

            #expect(Airgap.responseDelay == 1.5, "Response delay should be restored after scoped block")
        }

        @Test("scoped restores violation handler") func scopedRestoresViolationHandler() async {
            let outerCapture = ViolationCapture()
            Airgap.violationHandler = { outerCapture.record($0) }

            await Airgap.scoped {
                // Inside scoped, handler is no-op
                Airgap.violationHandler("should be swallowed")
            }

            Airgap.violationHandler("after scoped")
            #expect(outerCapture.count == 1, "Outer handler should be restored")
            #expect(outerCapture.messages.first?.contains("after scoped") ?? false)
        }

        @Test("scoped restores violation reporter") func scopedRestoresViolationReporter() async {
            let reporterCapture = ViolationReporterCapture()
            Airgap.violationReporter = { reporterCapture.record($0) }

            await Airgap.scoped {
                // scoped does not modify reporter, but verify restore works
            }

            #expect(Airgap.violationReporter != nil, "Reporter should be restored after scoped block")
        }

        @Test("scoped restores currentTestName") func scopedRestoresCurrentTestName() async {
            AirgapURLProtocol.currentTestName = "OriginalTest"

            await Airgap.scoped {
                // scoped does not set currentTestName itself
            }

            #expect(AirgapURLProtocol.currentTestName == "OriginalTest", "currentTestName should be restored")
        }

        @Test("scoped collects violations in warn mode") func scopedCollectsViolationsInWarnMode() async {
            await Airgap.scoped(mode: .warn) {
                let url = URL(string: "https://example.com/scoped-violation-test")!
                _ = try? await URLSession.shared.data(from: url)
            }

            // In warn mode, violations are reported via withKnownIssue so the test
            // does not fail. Verify the scope completed and Airgap is deactivated.
            #expect(!Airgap.isActive)
        }

        #if compiler(>=6.3)
            @Test("scoped warn mode records warning-severity issue") func scopedWarnModeRecordsWarning() async {
                let sawWarning = WarningFlag()
                await withKnownIssue(isIntermittent: true) {
                    await Airgap.scoped(mode: .warn) {
                        let url = URL(string: "https://example.com/scoped-warning-severity")!
                        _ = try? await URLSession.shared.data(from: url)
                    }
                } matching: { issue in
                    if issue.severity == .warning { sawWarning.set() }
                    return true
                }
                #expect(sawWarning.value, "Warn mode should record a warning-severity issue")
            }
        #endif

        @Test("violations JSON encoding round-trips") func violationsJSONEncodingRoundTrips() throws {
            let violation = Violation(
                testName: "t", httpMethod: "GET", url: "https://example.com/json", callStack: ["frame"])
            let data = try Airgap.encodeViolationsJSON([violation])
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode([Violation].self, from: data)
            #expect(decoded.count == 1)
            #expect(decoded.first?.url == "https://example.com/json")
        }

        @Test("grouping merges identical violations and preserves first-seen order")
        func groupingMergesIdenticalViolations() {
            let a1 = Violation(testName: "t", httpMethod: "GET", url: "https://example.com/a", callStack: ["first"])
            let b = Violation(testName: "t", httpMethod: "GET", url: "https://example.com/b", callStack: [])
            let a2 = Violation(testName: "t", httpMethod: "GET", url: "https://example.com/a", callStack: ["second"])
            let aPost = Violation(testName: "t", httpMethod: "POST", url: "https://example.com/a", callStack: [])
            let groups = Airgap.groupedViolations([a1, b, a2, aPost])
            let urls = groups.map(\.violation.url)
            let counts = groups.map(\.count)
            #expect(urls == ["https://example.com/a", "https://example.com/b", "https://example.com/a"])
            #expect(counts == [2, 1, 1])
            #expect(groups.first?.violation.callStack == ["first"])
        }

        @Test("text report shows a count for repeated violations") func textReportShowsCount() throws {
            let tempPath = FileManager.default.temporaryDirectory
                .appendingPathComponent("ng-report-group-\(UUID().uuidString).txt").path
            defer { try? FileManager.default.removeItem(atPath: tempPath) }
            for _ in 0 ..< 3 {
                Airgap.reportViolation(method: "GET", url: "https://example.com/retry", callStack: [], testName: "t")
            }
            Airgap.reportPath = tempPath
            Airgap.writeReport()
            let content = try String(contentsOfFile: tempPath, encoding: .utf8)
            let hasCount = content.contains("Count: 3")
            let hasTotal = content.contains("Total violations: 3")
            let occurrences = content.components(separatedBy: "URL: https://example.com/retry").count - 1
            #expect(hasCount)
            #expect(hasTotal)
            #expect(occurrences == 1)
            let summary = Airgap.violationSummary()
            let summaryOK = summary?.contains("3 violation(s) (1 unique)") ?? false
            #expect(summaryOK)
        }

        @Test("reportToSwiftTesting records one issue for identical violations") func reportRecordsOneIssue() {
            let violation = Violation(
                testName: "t", httpMethod: "GET", url: "https://example.com/dup", callStack: [])
            let messages = MessageRecorder()
            withKnownIssue {
                Airgap.reportToSwiftTesting([violation, violation, violation], mode: .fail)
            } matching: { issue in
                messages.record("\(issue.comments.first ?? "")")
                return true
            }
            let recorded = messages.values
            #expect(recorded.count == 1)
            let mentionsRepeat = recorded.first?.contains("repeated 3 times") ?? false
            #expect(mentionsRepeat)
        }

        @Test("scoped with violations attaches report without error") func scopedAttachesReport() async {
            await withKnownIssue("Airgap violation expected in fail mode") {
                await Airgap.scoped(mode: .fail) {
                    let url = URL(string: "https://example.com/scoped-attachment-test")!
                    _ = try? await URLSession.shared.data(from: url)
                }
            }
            #expect(!Airgap.isActive)
        }

        @Test("scoped reports violations in fail mode") func scopedReportsViolationsInFailMode() async {
            await withKnownIssue("Airgap violation expected in fail mode") {
                await Airgap.scoped(mode: .fail) {
                    let url = URL(string: "https://example.com/scoped-fail-test")!
                    _ = try? await URLSession.shared.data(from: url)
                }
            }

            #expect(!Airgap.isActive)
        }

        @Test("scoped attributes issues to the caller's source location")
        func scopedAttributesIssuesToCaller() async {
            let seen = LocationRecorder()
            var callLine = 0
            await withKnownIssue("Airgap violation expected in fail mode") {
                callLine = #line + 1
                await Airgap.scoped(mode: .fail) {
                    let url = URL(string: "https://example.com/scoped-source-location")!
                    _ = try? await URLSession.shared.data(from: url)
                }
            } matching: { issue in
                seen.record(issue.sourceLocation)
                return true
            }
            let locations = seen.values
            #expect(!locations.isEmpty, "Scoped should record at least one issue")
            let fileMatches: Bool = locations.allSatisfy { (location: SourceLocation) -> Bool in
                location.fileID.hasSuffix("AirgapScopedTests.swift")
            }
            let lineMatches: Bool = locations.allSatisfy { (location: SourceLocation) -> Bool in
                location.line == callLine
            }
            #expect(fileMatches)
            #expect(lineMatches)
        }

        @Test("reportToSwiftTesting honours an explicit source location")
        func reportHonoursExplicitSourceLocation() {
            let seen = LocationRecorder()
            let violation = Violation(
                testName: "t", httpMethod: "GET", url: "https://example.com/explicit-location", callStack: [])
            let explicit = SourceLocation(fileID: "Fake/Fake.swift", filePath: "/fake/Fake.swift", line: 4242, column: 1)
            withKnownIssue {
                Airgap.reportToSwiftTesting([violation], mode: .fail, sourceLocation: explicit)
            } matching: { issue in
                seen.record(issue.sourceLocation)
                return true
            }
            let matched: Bool = seen.values.contains { (location: SourceLocation) -> Bool in
                location.line == 4242 && location.fileID == "Fake/Fake.swift"
            }
            #expect(matched)
        }

        @Test("reportToSwiftTesting defaults to the current test's source location")
        func reportDefaultsToCurrentTestLocation() {
            let seen = LocationRecorder()
            let expected = Test.current?.sourceLocation
            let violation = Violation(
                testName: "t", httpMethod: "GET", url: "https://example.com/default-location", callStack: [])
            withKnownIssue {
                Airgap.reportToSwiftTesting([violation], mode: .fail)
            } matching: { issue in
                seen.record(issue.sourceLocation)
                return true
            }
            let hasExpected: Bool = expected != nil
            let allMatch: Bool = seen.values.allSatisfy { (location: SourceLocation) -> Bool in
                location == expected
            }
            #expect(hasExpected)
            #expect(!seen.values.isEmpty)
            #expect(allMatch)
        }

        @Test("scoped clears violations before body") func scopedClearsViolationsBeforeBody() async {
            // Pre-populate a violation
            Airgap.activate()
            Airgap.reportViolation(method: "GET", url: "https://pre.com", callStack: [], testName: "pre")
            Airgap.deactivate()
            #expect(Airgap.violations.count == 1)

            await Airgap.scoped {
                // Violations should be cleared at scope entry
                #expect(Airgap.violations.isEmpty, "Violations should be cleared at the start of scoped block")
            }
        }

        @Test("scoped with default mode uses current mode") func scopedWithDefaultModeUsesCurrentMode() async {
            Airgap.mode = .warn

            await Airgap.scoped {
                // configureFromEnvironment resets mode to .fail when AIRGAP_MODE is absent,
                // but we passed no explicit mode override, so the effective mode should
                // be whatever configureFromEnvironment set
            }

            // Mode should be restored to .warn
            #expect(Airgap.mode == .warn)
        }
    }
} // extension AllAirgapUnitTests

/// This suite lives OUTSIDE AllAirgapUnitTests so that scopeLockHeld is false,
/// exercising the lock acquisition branch in Airgap.scoped().
/// On Swift 6.1+ AllAirgapUnitTests applies .scopeLocked which sets
/// scopeLockHeld=true, causing scoped() to skip lock acquisition.
@Suite(.serialized)
struct ScopedLockAcquisitionTests {
    @Test("scoped acquires scope lock when not already held") func scopedAcquiresScopeLock() async {
        // scopeLockHeld is false here (no .scopeLocked parent), so scoped() must
        // acquire the lock itself — covering the lock acquisition branch.
        // Assert only inside the scope: global state outside it is unprotected
        // and would race with .scopeLocked tests in other suites.
        await Airgap.scoped {
            #expect(Airgap.isActive)
        }
    }
}
