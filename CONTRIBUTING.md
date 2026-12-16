# Contributing to Airgap

Thanks for your interest in contributing to Airgap!

## Prerequisites

- **Swift 6.1+** (Xcode 16.4+) for running tests
- SwiftLint and SwiftFormat are bundled as SwiftPM plugins — no separate installation needed

## Getting Started

```bash
git clone https://github.com/AirGap/swift-airgap.git
cd swift-airgap
swift build
swift test
```

## Project Structure

See [CLAUDE.md](CLAUDE.md) for a detailed overview of the architecture, key files, and design decisions.

## Running Tests

```bash
make test              # Unit + in-package integration tests
make test-integration  # Consumer integration tests
make test-all          # Everything
make test-coverage     # Tests with code coverage
make test-attachments  # Verify the attached airgap-violations.json via --attachments-path
make test-matrix       # Tests under every installed Xcode (see below)
make install-xcodes    # Install the extra Xcodes for older Swift versions
```

### Testing multiple Swift versions locally

`make test-matrix` runs `swift test` and `make test-swift-testing-consumer` once per `/Applications/Xcode*.app`, using `DEVELOPER_DIR` so your selected Xcode is never changed. It prints the Swift version for each run, skips an Xcode whose `swift --version` fails (for example one that does not run on your macOS), summarises pass/fail per Xcode, and exits non-zero if any fail.

The CI matrix maps Xcode to Swift as follows:

| Xcode | Swift |
|---|---|
| 16.2 | 6.0 |
| 16.4 | 6.1 |
| 26.2 | 6.2 |
| 26.4 | 6.3 |
| 27.x | 6.4 |

`make install-xcodes` installs 16.2, 16.4, 26.2 and 26.4 with [`xcodes`](https://github.com/XcodesOrg/xcodes) (`brew install xcodesorg/made/xcodes`; `brew install aria2` is recommended for faster downloads). It requires xcodes 2.1.0 or newer (older versions cannot log in to Apple ID, see [XcodesOrg/xcodes#447](https://github.com/XcodesOrg/xcodes/issues/447)); the script refuses to run with an older one. Upgrade with `brew upgrade xcodesorg/made/xcodes`; Homebrew may first need `brew trust --formula xcodesorg/made/xcodes`. It skips versions that are already installed and does not change the selected Xcode. `xcodes` signs in during `install`: it prompts for your Apple ID and 2FA code (when Apple requires it) and stores the credentials in the keychain, so run the target from a real terminal, not a non-interactive shell or a command runner that doesn't forward stdin; the script warns when stdin is not a terminal. It stops at the first failed install and reports which versions were not attempted; rerun it, since installed versions are skipped. If stored credentials are wrong, clear them with `xcodes signout` first. Airgap's scripts never handle credentials. To install a single version by hand: `xcodes install 26.2`. The version list lives in `scripts/xcode-versions.sh`; keep it in sync with `.github/workflows/ci.yml`.

## Linting & Formatting

```bash
make lint-check        # Check lint + format (same as CI)
make lint-fix          # Auto-fix lint + format issues
make lint              # SwiftLint via SwiftPM plugin
make format            # Auto-format via SwiftPM plugin
```

CI runs `make lint-check` on every PR. Run it locally before pushing to catch issues early, or use `make lint-fix` to auto-fix.

## Submitting Changes

1. Fork the repo and create a feature branch from `main`
2. Make your changes
3. Add or update tests as appropriate
4. Run `make test` and `make lint-check`
5. Update `CLAUDE.md` if you changed architecture, public API, or conventions
6. Open a pull request

## Code Style

- Swift 6 language mode with strict concurrency checking
- No external dependencies
- Thread safety via `NSLock` for shared mutable state
- Use `nonisolated(unsafe)` for lock-protected static vars (Swift 6 concurrency pattern)
