.PHONY: build test clean lint format lint-check lint-fix check test-coverage \
	build-swift6-consumer build-xctest-consumer \
	test-xctest-consumer test-nsprincipalclass-consumer test-swift-testing-consumer \
	test-attachments test-matrix install-xcodes test-integration test-all

build:
	swift build

test:
	swift test

clean:
	swift package clean

lint:
	ENABLE_SWIFTLINT=1 swift package plugin --allow-writing-to-package-directory swiftlint

format:
	ENABLE_SWIFTLINT=1 swift package plugin --allow-writing-to-package-directory swiftformat .

lint-check:
	ENABLE_SWIFTLINT=1 swift package plugin --allow-writing-to-package-directory swiftlint --strict
	ENABLE_SWIFTLINT=1 swift package plugin --allow-writing-to-package-directory swiftformat --lint .

check: lint-check test

lint-fix:
	ENABLE_SWIFTLINT=1 swift package plugin --allow-writing-to-package-directory swiftlint --fix
	ENABLE_SWIFTLINT=1 swift package plugin --allow-writing-to-package-directory swiftformat .

test-coverage:
	swift test --enable-code-coverage

# Integration test builds (compile-only)
build-swift6-consumer:
	swift build --package-path IntegrationTests/Swift6Consumer

build-xctest-consumer:
	swift build --build-tests --package-path IntegrationTests/XCTestConsumer

# Integration test runs
test-xctest-consumer:
	swift test --package-path IntegrationTests/XCTestConsumer

test-nsprincipalclass-consumer:
	cd IntegrationTests/NSPrincipalClassConsumer && \
		xcodebuild test \
			-scheme NSPrincipalClassConsumer-Package \
			-destination 'platform=macOS' \
			INFOPLIST_KEY_NSPrincipalClass=AirgapObserver

test-swift-testing-consumer:
	swift test --package-path IntegrationTests/SwiftTestingConsumer

# Runs the attachment probe with --attachments-path and validates the JSON written to disk
test-attachments:
	scripts/check-attachments.sh

# Runs swift test + the Swift Testing consumer under every installed /Applications/Xcode*.app
test-matrix:
	scripts/test-matrix.sh

# Installs the extra Xcode versions test-matrix needs (interactive: xcodes prompts for Apple ID)
install-xcodes:
	scripts/install-xcodes.sh

# Aggregate targets
test-integration: test-xctest-consumer test-nsprincipalclass-consumer test-swift-testing-consumer test-attachments

test-all: test test-integration
