# ``Airgap``

Block real HTTP/HTTPS requests during unit tests.

## Overview

Airgap is a test-time network interceptor. Once active, any test that makes a real HTTP, HTTPS or WebSocket request through `URLSession` is reported as a failure (or a warning), with the call stack that started the request. It works with both Swift Testing and XCTest and has no dependencies.

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:Configuration>
- <doc:Limitations>

### Activation

- ``Airgap/Airgap/activate()``
- ``Airgap/Airgap/deactivate()``
- ``Airgap/Airgap/isActive``

### Swift Testing

- ``AirgapTrait``
- ``Testing/Trait/airgapped``
- ``Airgap/Airgap/scoped(mode:allowedHosts:fileID:filePath:line:column:_:)``

### XCTest

- ``AirgapObserver``
- ``AirgapTestCase``

### Configuration

- ``Airgap/Airgap/mode``
- ``Airgap/Airgap/allowedHosts``
- ``Airgap/Airgap/allowRequest``
- ``Airgap/Airgap/passthroughProtocols``
- ``Airgap/Airgap/errorCode``
- ``Airgap/Airgap/responseDelay``
- ``Airgap/Airgap/withConfiguration(mode:allowedHosts:allowRequest:violationHandler:violationReporter:errorCode:responseDelay:body:)``
- ``Airgap/Airgap/withNetworkAccessAllowed(_:)-7z5lp``
- ``Airgap/Airgap/configureFromEnvironment()``

### Reporting

- ``Violation``
- ``Airgap/Airgap/violations``
- ``Airgap/Airgap/violationReporter``
- ``Airgap/Airgap/violationHandler``
- ``Airgap/Airgap/reportPath``
- ``Airgap/Airgap/writeReport()``
- ``Airgap/Airgap/violationSummary()``
- ``Airgap/Airgap/violationMessage(for:)``
