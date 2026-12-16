# CLAUDE.md — Swift Airgap

## Project Description

Airgap is a test-time network interceptor for Swift that blocks real HTTP/HTTPS requests during unit tests, catching accidental network access via URLProtocol registration, URLSessionConfiguration swizzling, and URLSessionTask.resume() swizzling.

## Build & Test

```bash
swift build
swift test
```

No external dependencies. No Xcode project file — pure SwiftPM.

## Architecture

Five interception mechanisms work together:

1. **URLProtocol registration** (`URLProtocol.registerClass`) — catches requests made via `URLSession.shared`
2. **URLSessionConfiguration swizzling** — swizzles `.default` and `.ephemeral` getters to inject `AirgapURLProtocol` into `protocolClasses`, catching sessions created from standard configurations
3. **URLSession.init swizzling** — swizzles the designated initializer `initWithConfiguration:delegate:delegateQueue:` to inject `AirgapURLProtocol` at session creation time, catching sessions created from configs obtained before `activate()` or from custom-built configs (not `.background`: background sessions do not honour custom `protocolClasses`)
4. **URLSessionTask.resume() swizzling** — captures accurate call stacks at the point where user code initiates the request (not deep inside URLProtocol machinery); also intercepts WebSocket and stream tasks directly since URLProtocol cannot intercept them
5. **WebSocket and stream task interception** — `URLSessionWebSocketTask`, `ws://`/`wss://` schemes and `URLSessionStreamTask` (raw TCP, method `STREAM`, host from `originalRequest.url`) are detected in the resume swizzle, `allowedHosts`/`allowRequest` are applied, violations are reported, and the task is cancelled

Intercepted requests receive a configurable error code (default `NSURLErrorNotConnectedToInternet`). Non-HTTP schemes (file://, data://) pass through. In `canInit(with:)`, the check order is: active/allowed → scheme filter → allowed hosts (exact or wildcard) → `allowRequest` predicate → passthrough protocols → intercept.

## Key Files

| File | Purpose |
|---|---|
| `Sources/Airgap/Airgap.swift` | Main API: activate/deactivate, mode, allowed hosts (exact or `*.example.com` wildcard), `allowRequest` predicate, `passthroughProtocols`, violation reporting (text and JSON formats), `isActive`, `violationReporter`, `violationMessage(for:)`, `errorCode`, `responseDelay`, `withConfiguration()`, `withNetworkAccessAllowed()`, `writeReport() -> Bool` |
| `Sources/Airgap/AirgapURLProtocol.swift` | URLProtocol subclass that intercepts HTTP/HTTPS requests |
| `Sources/Airgap/AirgapObserver.swift` | XCTestObservation-based lifecycle hook (bundle-level activation) |
| `Sources/Airgap/AirgapTestCase.swift` | XCTestCase subclass for per-test activation; `configure()` hook for subclass customization |
| `Sources/Airgap/AirgapTrait.swift` | Swift Testing trait for `.airgapped` annotation and `Airgap.scoped()` manual scoping API. Sets a no-op violation handler during the test body; violations are collected in `Airgap.violations` and reported via `Issue.record()` (or `withKnownIssue` in warn mode) in the trait's/scope's defer block (via shared `Airgap.reportToSwiftTesting`), ensuring correct test attribution. In warn mode, Swift 6.3+ (`#if compiler(>=6.3)`) records `.warning`-severity issues; older compilers use `withKnownIssue`. Swift 6.2+ (`#if compiler(>=6.2)`) attaches `airgap-violations.json` via `Attachment.record`. Runtime scoping via `TestScoping` requires Swift 6.1+; on earlier compilers use `Airgap.scoped()` instead. |
| `Sources/Airgap/AsyncMutex.swift` | Async-compatible mutex for serializing `.airgapped` test scopes |
| `Sources/Airgap/Violation.swift` | Sendable/Codable data model for captured violations |

## Conventions

- **Swift 6** language mode with strict concurrency checking (`.airgapped` trait scoping requires Swift 6.1+)
- **No external dependencies**
- **Thread safety** via `NSLock` — all mutable shared state is lock-protected
- **Platforms**: iOS 16+, macOS 13+, tvOS 16+, watchOS 9+
- **`nonisolated(unsafe)`** used for lock-protected static vars (Swift 6 concurrency pattern)
- **`@unchecked Sendable`** used sparingly for lock-protected helper types in tests

## Test Targets

| Target | Framework | Purpose |
|---|---|---|
| `AirgapUnitTests` | Swift Testing | Unit tests for all core functionality |
| `AirgapXCTestIntegrationTests` | XCTest | Integration tests for XCTest-based activation flows |
| `AirgapSwiftTestingIntegrationTests` | Swift Testing | Integration tests for the `.airgapped` trait |

### Consumer Integration Tests

Standalone packages in `IntegrationTests/` that depend on Airgap as an external consumer would. They verify that all public API patterns work correctly from outside the main package.

| Package | Framework | Purpose |
|---|---|---|
| `IntegrationTests/XCTestConsumer` | XCTest | `AirgapTestCase`, manual base class, manual per-test, environment variables |
| `IntegrationTests/SwiftTestingConsumer` | Swift Testing | `.airgapped` trait at test and suite level, trait configuration, violation attribution |
| `IntegrationTests/NSPrincipalClassConsumer` | XCTest | `AirgapObserver` via `NSPrincipalClass` (requires Xcode/xcodebuild) |

## Why `.airgapped` Tests Are Serialized

Airgap relies on process-global static state: `isActive`, `violationHandler`, `currentTestName`, `allowedHosts`, `mode`, `errorCode`, `responseDelay`, etc. The `.airgapped` trait's `provideScope` does a save → configure → run → restore cycle across all of these properties. If two `.airgapped` scopes ran concurrently, they would stomp on each other's configuration — violations get attributed to the wrong test, wrong handlers fire, and one scope's `deactivate()` kills the other's interception.

To prevent this, `provideScope` acquires `Airgap.scopeLock` (an `AsyncMutex`) for the entire test body. This serializes all `.airgapped` tests process-wide, regardless of suite structure.

### Why not task-local values?

`URLProtocol.startLoading()` runs on Apple's internal `com.apple.CFNetwork.CustomProtocols` thread, **not** in the caller's task context. Task-local values don't propagate there, so there's no way to use structured concurrency to scope state per-test.

### Why AsyncMutex instead of NSLock?

`provideScope` is an `async` function that `await`s the test body. Holding an `NSLock` across a suspension point is undefined behavior — you may resume on a different thread, and `NSLock` requires unlock on the same thread as lock. `AsyncMutex` uses `CheckedContinuation` to queue waiters, so it's safe to hold across `await`.

### Cross-target serialization via ScopeLockTrait

`swift test` runs all Swift Testing targets in a single process. `@Suite(.serialized)` only serializes within a single suite hierarchy — it has no effect across targets. To prevent cross-target state races, both `AllAirgapUnitTests` and `AllAirgapSwiftTestingTests` apply `.scopeLocked`, a lightweight `TestScoping` trait that acquires `Airgap.scopeLock` for each test. This serializes all Swift Testing tests process-wide through the same `AsyncMutex`.

To support nesting (e.g., `.scopeLocked` on the parent suite + `.airgapped` on a child), `AirgapTrait.provideScope` checks a task-local flag (`Airgap.scopeLockHeld`) and skips lock acquisition if an outer scope already holds it. `ScopeSerializationTests` lives outside the `.scopeLocked` parent because it acquires `scopeLock` directly in its test body — nesting it would deadlock.

### What about XCTest?

The scope lock is **not** applied to XCTest paths (`AirgapObserver`, `AirgapTestCase`). XCTest's parallel execution model runs test **targets** in separate processes (no shared state issue) and test **classes** sequentially within a process by default. The observer pattern keeps Airgap active for the entire bundle, and `AirgapTestCase` does per-test activate/deactivate.

### Path to true parallel support

The only viable approach would be **request-level tagging**: inject a scope identifier (e.g., via a custom URLProtocol property) in the `resume()` swizzle, then look it up in `startLoading()` to route the violation to the correct scope's handler. This requires per-scope configuration storage keyed by scope ID, but would eliminate the serialization constraint. This is a significant architectural change not currently planned.

## KMP (Kotlin Multiplatform) Network Interception Analysis

### Summary

Airgap's existing swizzling already catches most KMP network requests on Apple platforms because Ktor's Darwin engine uses `NSURLSession` with standard `URLSessionConfiguration` under the hood.

### How Ktor Works on Apple Platforms

- Ktor's Darwin engine creates `NSURLSession` instances from `URLSessionConfiguration` (typically `.default`)
- All HTTP requests go through Apple's networking stack via `NSURLSession`
- Ktor also supports custom preconfigured sessions via `usePreconfiguredSession()`

### What Already Works

- `swizzleSessionConfigurations()` injects `AirgapURLProtocol` into `.default` and `.ephemeral` config getters
- Since Ktor's Darwin engine creates sessions from standard configurations, requests are intercepted
- `URLProtocol.registerClass()` also covers `URLSession.shared`

### Known Gaps

1. **Sessions created before `activate()` with non-standard configs** — sessions created before `Airgap.activate()` bypass all swizzling since the session already exists. The `URLSession.init` swizzle closes the gap for sessions created *after* activation, even from pre-activation configs or non-standard configs (not `.background`).
2. **Other KMP HTTP clients** — custom expect/actual implementations using raw platform networking depend on whether they go through `URLSession`

### Verification

The `AirgapTests` target includes proof-of-concept tests (`testKtorDarwinEnginePatternIsIntercepted`, `testSessionFromPreActivationConfigIsInterceptedViaInitSwizzle`, `testBackgroundConfigIsInterceptedViaInitSwizzle`) that simulate Ktor's Darwin engine pattern and verify that violations are captured, including for configs obtained before activation and non-standard config types.
