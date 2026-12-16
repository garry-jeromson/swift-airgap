#!/usr/bin/env bash
# Installs the Xcode versions listed in scripts/xcode-versions.sh using `xcodes`.
# Skips versions already installed. Never changes the selected Xcode.
# Run in an interactive terminal: xcodes prompts for Apple ID credentials itself;
# this script neither reads nor stores them.
set -euo pipefail

cd "$(dirname "$0")"
# shellcheck source=xcode-versions.sh
. ./xcode-versions.sh

if ! command -v xcodes > /dev/null 2>&1; then
    echo "error: 'xcodes' is not installed. Install it with: brew install xcodesorg/made/xcodes" >&2
    exit 1
fi

if ! command -v aria2c > /dev/null 2>&1; then
    echo "tip: install aria2 for much faster downloads: brew install aria2"
fi

# `xcodes installed` prints lines like "16.4 (16F6)<TAB>/Applications/Xcode-16.4.0.app".
installed="$(xcodes installed 2> /dev/null | awk '{print $1}')"

failed=0
for version in $XCODE_VERSIONS; do
    # Match "16.4" as well as "16.4.0".
    if printf '%s\n' "$installed" | grep -Eq "^${version//./\\.}(\\.0)?$"; then
        echo "Xcode $version already installed, skipping."
        continue
    fi
    echo "Installing Xcode $version ..."
    if ! xcodes install "$version"; then
        echo "error: failed to install Xcode $version" >&2
        failed=1
    fi
done
exit "$failed"
