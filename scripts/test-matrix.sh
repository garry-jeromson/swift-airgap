#!/usr/bin/env bash
# Runs `swift test` and the Swift Testing consumer tests under every installed
# /Applications/Xcode*.app, one DEVELOPER_DIR at a time, then prints a pass/fail summary.
# Exits non-zero if any Xcode fails. Install more Xcodes with `make install-xcodes`.
set -uo pipefail

cd "$(dirname "$0")/.."

shopt -s nullglob
apps=(/Applications/Xcode*.app)
if [ ${#apps[@]} -eq 0 ]; then
    echo "error: no /Applications/Xcode*.app found" >&2
    exit 1
fi

summary=()
failed=0

for app in "${apps[@]}"; do
    name="$(basename "$app")"
    export DEVELOPER_DIR="$app/Contents/Developer"

    if ! version_out="$(swift --version 2>&1)"; then
        echo "=== $name: SKIP (swift --version failed; Xcode may not run on this macOS) ==="
        summary+=("SKIP  $name")
        continue
    fi
    swift_version="$(printf '%s\n' "$version_out" | grep -o 'Swift version [0-9.]*' | head -1)"
    echo
    echo "=== $name: $swift_version ==="

    result="PASS"
    for step in "swift test" "make test-swift-testing-consumer"; do
        echo "--- $name: $step"
        if ! $step; then
            result="FAIL ($step)"
            failed=1
            break
        fi
    done
    summary+=("$result  $name  [$swift_version]")
done

echo
echo "=== Summary ==="
printf '%s\n' "${summary[@]}"
exit "$failed"
