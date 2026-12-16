# Getting Started

Add Airgap to your test target and choose how to activate it.

## Installation

```swift
.package(url: "https://github.com/garry-jeromson/swift-airgap.git", from: "2.0.0")
```

Add `"Airgap"` to your test target's dependencies.

## Swift Testing

Apply the `.airgapped` trait to a suite or a single test. Violations are recorded as issues on the test that caused them.

```swift
import Airgap
import Testing

@Suite(.airgapped)
struct MyFeatureTests {
    @Test func fetchData() async throws {
        // Any HTTP/HTTPS request here records an Issue
    }
}

@Test(.airgapped(allowedHosts: ["localhost"]))
func talksToLocalServer() async throws { }
```

The trait's runtime scoping needs Swift 6.1 or later. On earlier compilers use ``Airgap/Airgap/scoped(mode:allowedHosts:fileID:filePath:line:column:_:)`` instead:

```swift
@Test func fetchData() async throws {
    try await Airgap.scoped {
        // Any HTTP/HTTPS request here records an Issue
    }
}
```

## XCTest

Pick the widest option that suits you.

- **Whole test target (Xcode bundles):** set `NSPrincipalClass` in the test bundle's Info.plist, or `INFOPLIST_KEY_NSPrincipalClass` in build settings, to `AirgapObserver`. SwiftPM test targets have no Info.plist, so this does not work there.
- **Base class:** subclass ``AirgapTestCase``. Airgap is activated in `setUp` and deactivated in `tearDown`. Override `configure()` to customise per suite.
- **Manual:** call ``Airgap/Airgap/activate()`` and ``Airgap/Airgap/deactivate()`` yourself.

```swift
final class MyTests: AirgapTestCase {
    func testFetch() {
        // Real network requests fail this test
    }
}
```

``AirgapObserver`` keeps Airgap active for the whole bundle. ``AirgapTestCase`` toggles it per test.

## Environment variables

``Airgap/Airgap/configureFromEnvironment()`` is called automatically by ``AirgapObserver`` and ``AirgapTestCase``. Set these in your Xcode scheme or CI environment:

| Variable | Example | Effect |
|---|---|---|
| `AIRGAP_MODE` | `warn` | Report violations without failing tests |
| `AIRGAP_REPORT_PATH` | `/path/to/report.txt` | Write a violation report to this path |
| `AIRGAP_ALLOWED_HOSTS` | `localhost,127.0.0.1` | Comma-separated hosts to allow |
| `AIRGAP_ERROR_CODE` | `-1009` | Error code delivered to blocked requests |
