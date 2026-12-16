# Limitations

What Airgap cannot see, and why `.airgapped` tests run one at a time.

## What Airgap can't intercept

Airgap hooks `URLSession`. Traffic that never goes through a `URLSession` data, download, upload, WebSocket or stream task is invisible to it. Inject a client or mock at your own abstraction layer instead.

- **Network.framework (`NWConnection`, `NWBrowser`), BSD sockets and CFStream** bypass `URLSession` entirely. Put them behind a protocol and fake it in tests.
- **`WKWebView`** loads content in a separate process. Use a stub `WKURLSchemeHandler` or local HTML.
- **AVFoundation streaming (`AVPlayer`, `AVURLAsset` with remote URLs)** is handled by system media services. Use local media files.
- **Background sessions** (`URLSessionConfiguration.background(withIdentifier:)`) are run by a system daemon that ignores custom `protocolClasses`. Wrap their creation and inject a fake.
- **`Data(contentsOf:)` with remote URLs** does not use `URLProtocol`. Use `URLSession` instead.

Sessions created before ``Airgap/Airgap/activate()`` with a non-standard configuration may also escape interception. Activate early, for example with ``AirgapObserver``.

## Serialized scopes

Airgap keeps its state in process-global storage: whether it is active, the violation handler, the current test name, allowed hosts, mode and so on. The `.airgapped` trait saves that state, configures it, runs the test and restores it. If two scopes ran concurrently they would overwrite each other, attributing violations to the wrong test or deactivating interception under a running one.

So all `.airgapped` tests and ``Airgap/Airgap/scoped(mode:allowedHosts:fileID:filePath:line:column:_:)`` calls are serialized process-wide with an async-safe lock. Task-local values cannot replace this, because `URLProtocol` loads requests on a CFNetwork thread outside the caller's task context.

XCTest paths are not locked: test bundles run in separate processes and classes run sequentially by default.

## Swift version requirements

The `.airgapped` trait activates and deactivates Airgap through Swift Testing's `TestScoping`, which requires Swift 6.1 or later. On earlier compilers the trait compiles but has no runtime effect, so use ``Airgap/Airgap/scoped(mode:allowedHosts:fileID:filePath:line:column:_:)`` instead. XCTest support works on every supported Swift version.
