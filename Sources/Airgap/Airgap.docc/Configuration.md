# Configuration

Control what Airgap blocks, how it reports, and what it lets through.

## Modes

``Airgap/Airgap/mode`` is `.fail` by default: a violation fails the test. Use `.warn` to surface violations as warnings without failing, which is handy when adopting Airgap in an existing suite.

```swift
Airgap.mode = .warn
```

## Allowed hosts

``Airgap/Airgap/allowedHosts`` lets matching hosts through. Matching is case-insensitive and supports wildcards.

```swift
Airgap.allowedHosts = ["localhost", "127.0.0.1", "*.mock-server.local"]
```

`*.example.com` matches the apex `example.com` and every subdomain, but not lookalikes such as `badexample.com`. Allowed hosts persist across `activate()` and `deactivate()`.

## Per-request rules

For finer control, set ``Airgap/Airgap/allowRequest`` to a predicate. It runs after the allowed-hosts check; returning `true` lets the request through.

```swift
Airgap.allowRequest = { $0.url?.path.hasPrefix("/health") == true }
```

## Passthrough protocols

To use a mocking framework such as Mocker or OHHTTPStubs, list its `URLProtocol` in ``Airgap/Airgap/passthroughProtocols``. Requests the mock handles go through; unmocked requests are still blocked.

```swift
Airgap.passthroughProtocols = [MockingURLProtocol.self]
```

## Opting out

Use ``Airgap/Airgap/withNetworkAccessAllowed(_:)-7z5lp`` to allow network access for one block. The previous state is restored afterwards, even if the body throws. An async overload exists too.

``Airgap/Airgap/withConfiguration(mode:allowedHosts:allowRequest:violationHandler:violationReporter:errorCode:responseDelay:body:)`` temporarily overrides several settings and restores them afterwards.

## Error code and delay

Blocked requests fail with ``Airgap/Airgap/errorCode`` (default `NSURLErrorNotConnectedToInternet`). Set ``Airgap/Airgap/responseDelay`` to simulate slow failures when testing loading states or timeouts.

## Reports

Every blocked request is captured as a ``Violation`` in ``Airgap/Airgap/violations``. To consume them:

- Set ``Airgap/Airgap/violationReporter`` to receive each ``Violation`` as it happens.
- Set ``Airgap/Airgap/reportPath`` (or `AIRGAP_REPORT_PATH`) and call ``Airgap/Airgap/writeReport()`` to write a text or JSON report, depending on the file extension.
- Use ``Airgap/Airgap/violationSummary()`` and ``Airgap/Airgap/violationMessage(for:)`` to format them yourself.

Identical violations are grouped in reports. On Swift 6.2 and later, `.airgapped` and `Airgap.scoped()` also attach a JSON report of the scope's violations to the test.
