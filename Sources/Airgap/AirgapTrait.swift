import Foundation

#if canImport(Testing)
    import Testing

    /// A Swift Testing trait that activates Airgap for the duration of a test or suite.
    ///
    /// ## Usage
    ///
    /// Apply to an entire suite:
    /// ```swift
    /// @Suite(.airgapped)
    /// struct MyFeatureTests {
    ///     @Test func fetchData() async throws {
    ///         // Any HTTP/HTTPS request here will record an Issue
    ///     }
    /// }
    /// ```
    ///
    /// Apply to an individual test:
    /// ```swift
    /// @Test(.airgapped)
    /// func fetchData() async throws { ... }
    /// ```
    ///
    /// ## Opting out individual tests
    ///
    /// Within a guarded suite, call `Airgap.allowNetworkAccess()` at the start of
    /// any test that legitimately needs network access:
    /// ```swift
    /// @Test func integrationTest() async throws {
    ///     Airgap.allowNetworkAccess()
    ///     // Real network calls are allowed here
    /// }
    /// ```
    ///
    /// ## Violation reporting
    ///
    /// Violations are reported via `Issue.record()` automatically.
    ///
    /// > Note: The `provideScope` runtime scoping (which activates/deactivates Airgap around each
    /// > test) requires Swift 6.1+ (`TestScoping` protocol). Before Swift 6.1, the trait compiles
    /// > and can be applied as metadata, but has no runtime scoping effect — use
    /// > `Airgap.scoped()` instead.
    @available(iOS 16.0, macOS 13.0, tvOS 16.0, watchOS 9.0, *)
    public struct AirgapTrait: TestTrait, SuiteTrait {
        /// Additional hosts to allow through the guard for the duration of this scope.
        private let additionalAllowedHosts: Set<String>

        /// Optional mode override for this scope.
        private let modeOverride: Airgap.Mode?

        /// Creates a trait with an optional mode override and extra allowed hosts.
        public init(mode: Airgap.Mode? = nil, allowedHosts: Set<String> = []) {
            self.modeOverride = mode
            self.additionalAllowedHosts = allowedHosts
        }
    }

    @available(iOS 16.0, macOS 13.0, tvOS 16.0, watchOS 9.0, *)
    extension Airgap {
        /// Reports a scope's collected violations to Swift Testing.
        ///
        /// Identical violations (same test, method and URL) are recorded once, with a repeat count.
        /// The attached JSON report still contains every violation.
        ///
        /// - Fail mode: each violation is recorded as an error issue.
        /// - Warn mode: on Swift 6.3+ each violation is recorded as a warning-severity issue
        ///   (which does not fail the test); on older compilers it is wrapped in `withKnownIssue`.
        ///
        /// On Swift 6.2+, a JSON report of the violations is also attached to the current test.
        ///
        /// Issues and the attachment are attributed to `sourceLocation` when given, otherwise to
        /// the current test's declaration (`Test.current`), so they do not point into Airgap's own sources.
        static func reportToSwiftTesting(
            _ collected: [Violation],
            mode: Mode,
            sourceLocation: SourceLocation? = nil) {
            guard !collected.isEmpty else { return }
            let location = sourceLocation ?? Test.current?.sourceLocation
                ?? SourceLocation(fileID: #fileID, filePath: #filePath, line: #line, column: #column)
            for (violation, count) in groupedViolations(collected) {
                var message = violationMessage(for: violation)
                if count > 1 { message += " (repeated \(count) times)" }
                if mode == .warn {
                    #if compiler(>=6.3)
                        Issue.record("\(message)", severity: .warning, sourceLocation: location)
                    #else
                        withKnownIssue("Airgap violation (warning mode)", sourceLocation: location) {
                            Issue.record("\(message)", sourceLocation: location)
                        }
                    #endif
                } else {
                    Issue.record("\(message)", sourceLocation: location)
                }
            }
            #if compiler(>=6.2)
                do {
                    let data = try encodeViolationsJSON(collected)
                    Attachment.record(Array(data), named: violationsAttachmentName, sourceLocation: location)
                } catch {
                    fputs("Airgap: Failed to attach violation report: \(error)\n", stderr)
                }
            #endif
        }

        /// File name used for the violation report attached to a test.
        static let violationsAttachmentName = "airgap-violations.json"
    }

    @available(iOS 16.0, macOS 13.0, tvOS 16.0, watchOS 9.0, *)
    public extension Airgap {
        /// Activates Airgap for the duration of `body`, with automatic scope serialization,
        /// state save/restore, and violation reporting via `Issue.record()`.
        ///
        /// This is a standalone alternative to the `.airgapped` trait before Swift 6.1, where
        /// `TestScoping` is not available. On Swift 6.1+, prefer the `.airgapped` trait instead.
        ///
        /// ```swift
        /// @Test func myTest() async throws {
        ///     try await Airgap.scoped {
        ///         // Any HTTP/HTTPS request here will record an Issue
        ///     }
        /// }
        /// ```
        ///
        /// - Parameters:
        ///   - mode: Optional mode override (`.fail` or `.warn`). Defaults to the current mode.
        ///   - allowedHosts: Additional hosts to allow through the guard for this scope.
        ///   - fileID: Captured automatically; with the following three parameters it identifies
        ///     the call site, which violation issues are attributed to. Leave at the defaults.
        ///   - filePath: See `fileID`.
        ///   - line: See `fileID`.
        ///   - column: See `fileID`.
        ///   - body: The test body to run with Airgap active.
        static func scoped(
            mode: Mode? = nil,
            allowedHosts: Set<String> = [],
            fileID: String = #fileID,
            filePath: String = #filePath,
            line: Int = #line,
            column: Int = #column,
            _ body: () async throws -> Void) async rethrows {
            // If an outer scope (e.g. ScopeLockTrait) already holds the lock,
            // skip acquisition to avoid deadlock.
            let alreadyHeld = scopeLockHeld
            if !alreadyHeld {
                await scopeLock.lock()
            }
            defer {
                if !alreadyHeld {
                    scopeLock.unlock()
                }
            }

            // Save all mutable state
            let previousHandler = violationHandler
            let previousReporter = violationReporter
            let previousAllowedHosts = self.allowedHosts
            let previousAllowRequest = self.allowRequest
            let previousMode = self.mode
            let previousErrorCode = errorCode
            let previousResponseDelay = responseDelay
            let previousTestName = AirgapURLProtocol.currentTestName

            configureFromEnvironment()
            let effectiveMode = mode ?? self.mode
            // No-op handler: violations are still collected in Airgap.violations
            // by reportViolation(). We report them in the defer block below,
            // where we're in the test's task context for correct attribution.
            violationHandler = { _ in }
            if !allowedHosts.isEmpty {
                self.allowedHosts = self.allowedHosts.union(allowedHosts)
            }
            if let mode {
                self.mode = mode
            }
            clearViolations()
            activate()

            defer {
                // Report violations from within the test's task context so
                // Swift Testing can attribute Issues to the correct test.
                Airgap.reportToSwiftTesting(
                    violations,
                    mode: effectiveMode,
                    sourceLocation: SourceLocation(fileID: fileID, filePath: filePath, line: line, column: column))

                if let summary = violationSummary() {
                    print(summary)
                }
                writeReport()
                deactivate()
                violationHandler = previousHandler
                violationReporter = previousReporter
                self.allowedHosts = previousAllowedHosts
                self.allowRequest = previousAllowRequest
                self.mode = previousMode
                errorCode = previousErrorCode
                responseDelay = previousResponseDelay
                AirgapURLProtocol.currentTestName = previousTestName
            }

            try await $scopeLockHeld.withValue(true) {
                try await body()
            }
        }
    }

    #if swift(>=6.1)
        @available(iOS 16.0, macOS 13.0, tvOS 16.0, watchOS 9.0, *)
        extension AirgapTrait: TestScoping {
            /// Activates Airgap for the duration of a single test or suite scope.
            ///
            /// Acquires `Airgap.scopeLock` (unless already held by an outer scope), saves all mutable
            /// Airgap state, applies configuration from the trait parameters and environment, runs the
            /// test body, then restores all state. This ensures test-level isolation even though Airgap
            /// uses process-global static properties.
            public func provideScope(
                for test: Test,
                testCase _: Test.Case?,
                performing function: @Sendable () async throws -> Void) async throws {
                // If an outer scope (e.g. ScopeLockTrait) already holds the lock,
                // skip acquisition to avoid deadlock.
                let alreadyHeld = Airgap.scopeLockHeld
                if !alreadyHeld {
                    await Airgap.scopeLock.lock()
                }
                defer {
                    if !alreadyHeld {
                        Airgap.scopeLock.unlock()
                    }
                }

                // Save all mutable state
                let previousHandler = Airgap.violationHandler
                let previousReporter = Airgap.violationReporter
                let previousAllowedHosts = Airgap.allowedHosts
                let previousAllowRequest = Airgap.allowRequest
                let previousMode = Airgap.mode
                let previousErrorCode = Airgap.errorCode
                let previousResponseDelay = Airgap.responseDelay
                let previousTestName = AirgapURLProtocol.currentTestName

                Airgap.configureFromEnvironment()
                let effectiveMode = modeOverride ?? Airgap.mode
                // No-op handler: violations are still collected in Airgap.violations
                // by reportViolation(). We report them in the defer block below,
                // where we're in the test's task context for correct attribution.
                Airgap.violationHandler = { _ in }
                if !additionalAllowedHosts.isEmpty {
                    Airgap.allowedHosts = Airgap.allowedHosts.union(additionalAllowedHosts)
                }
                if let modeOverride {
                    Airgap.mode = modeOverride
                }
                AirgapURLProtocol.currentTestName = test.name
                Airgap.clearViolations()
                Airgap.activate()

                defer {
                    // Report violations from within the test's task context so
                    // Swift Testing can attribute Issues to the correct test.
                    Airgap.reportToSwiftTesting(Airgap.violations, mode: effectiveMode)

                    if let summary = Airgap.violationSummary() {
                        print(summary)
                    }
                    Airgap.writeReport()
                    Airgap.deactivate()
                    Airgap.violationHandler = previousHandler
                    Airgap.violationReporter = previousReporter
                    Airgap.allowedHosts = previousAllowedHosts
                    Airgap.allowRequest = previousAllowRequest
                    Airgap.mode = previousMode
                    Airgap.errorCode = previousErrorCode
                    Airgap.responseDelay = previousResponseDelay
                    AirgapURLProtocol.currentTestName = previousTestName
                }

                try await Airgap.$scopeLockHeld.withValue(true) {
                    try await function()
                }
            }
        }
    #endif

    @available(iOS 16.0, macOS 13.0, tvOS 16.0, watchOS 9.0, *)
    public extension Trait where Self == AirgapTrait {
        /// Activates Airgap for the duration of the test or suite.
        static var airgapped: Self {
            Self()
        }

        /// Activates Airgap with specific hosts allowed through the guard.
        static func airgapped(allowedHosts: Set<String>) -> Self {
            Self(allowedHosts: allowedHosts)
        }

        /// Activates Airgap with a specific mode.
        static func airgapped(mode: Airgap.Mode) -> Self {
            Self(mode: mode)
        }

        /// Activates Airgap with a specific mode and allowed hosts.
        static func airgapped(mode: Airgap.Mode, allowedHosts: Set<String>) -> Self {
            Self(mode: mode, allowedHosts: allowedHosts)
        }
    }
#endif
