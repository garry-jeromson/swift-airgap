#!/usr/bin/env bash
# Runs the SwiftTestingConsumer attachment probe test with --attachments-path and validates
# the airgap-violations.json that Swift Testing writes to disk.
# Skips (exit 0) when the toolchain's `swift test` lacks --attachments-path.
set -euo pipefail

cd "$(dirname "$0")/.."

PROBE_URL="https://airgap-attachment-check.invalid/probe"

if ! swift test --help 2>&1 | grep -q -- '--attachments-path'; then
    echo "SKIP: this toolchain ($(swift --version 2>&1 | head -1)) has no 'swift test --attachments-path'; skipping attachment check."
    exit 0
fi

dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT

swift test --package-path IntegrationTests/SwiftTestingConsumer \
    --filter AttachmentTests --attachments-path "$dir"

# Swift Testing writes the attachment under its preferred name, uniquing it on collision
# (e.g. airgap-violations-1.json), so match by prefix.
file="$(find "$dir" -type f -name 'airgap-violations*.json' | head -1)"
if [ -z "$file" ]; then
    echo "FAIL: no airgap-violations*.json found in $dir. Contents:" >&2
    find "$dir" -type f >&2
    exit 1
fi

# Parse (rather than grep) so JSON-escaped slashes in the URL do not matter.
python3 - "$file" "$PROBE_URL" <<'PY' || { echo "FAIL: $file failed validation" >&2; exit 1; }
import json, sys
path, probe = sys.argv[1], sys.argv[2]
with open(path) as f:
    data = json.load(f)
assert isinstance(data, list) and data, "expected a non-empty JSON array"
assert any(v.get("url") == probe for v in data), "probe URL not found: " + probe
assert all("httpMethod" in v for v in data), 'missing "httpMethod"'
PY

echo "OK: $(basename "$file") is valid JSON and contains the probe URL and httpMethod."
