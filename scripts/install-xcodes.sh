#!/usr/bin/env bash
# Installs the Xcode versions listed in scripts/xcode-versions.sh using `xcodes`.
# Skips versions already installed. Never changes the selected Xcode.
# Run in an interactive terminal: xcodes prompts for Apple ID credentials itself;
# this script neither reads nor stores them.
set -euo pipefail

cd "$(dirname "$0")"
# shellcheck source=xcode-versions.sh
. ./xcode-versions.sh

# Oldest xcodes that can log in to Apple ID. Older releases fail every install with
# "DecodingError ... Unexpected character '<'": https://github.com/XcodesOrg/xcodes/issues/447
MIN_XCODES_VERSION="2.1.0"

# Returns 0 if version $1 is older than version $2 (numeric, per component).
version_lt() {
    local -a a b
    local i x y
    IFS=. read -r -a a <<< "$1"
    IFS=. read -r -a b <<< "$2"
    for ((i = 0; i < ${#a[@]} || i < ${#b[@]}; i++)); do
        x=$((10#${a[i]:-0}))
        y=$((10#${b[i]:-0}))
        if ((x < y)); then return 0; fi
        if ((x > y)); then return 1; fi
    done
    return 1
}

if ! command -v xcodes > /dev/null 2>&1; then
    echo "error: 'xcodes' is not installed. Install it with: brew install xcodesorg/made/xcodes" >&2
    exit 1
fi

xcodes_version="$(xcodes version 2> /dev/null | head -n 1 | tr -d '[:space:]' || true)"
if [[ "$xcodes_version" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
    if version_lt "$xcodes_version" "$MIN_XCODES_VERSION"; then
        cat >&2 <<EOF
error: xcodes $xcodes_version is too old for Apple ID login (need $MIN_XCODES_VERSION or newer).
Every install would fail with a JSON DecodingError: https://github.com/XcodesOrg/xcodes/issues/447
Upgrade with: brew upgrade xcodesorg/made/xcodes
  (Homebrew may first need: brew trust --formula xcodesorg/made/xcodes)
or download a release from https://github.com/XcodesOrg/xcodes/releases
EOF
        exit 1
    fi
else
    echo "warning: could not parse 'xcodes version' output ('$xcodes_version'); continuing." >&2
fi

if ! command -v aria2c > /dev/null 2>&1; then
    echo "tip: install aria2 for much faster downloads: brew install aria2"
fi

# `xcodes installed` prints lines like "16.4 (16F6)<TAB>/Applications/Xcode-16.4.0.app".
installed="$(xcodes installed 2> /dev/null | awk '{print $1}')"

if [ ! -t 0 ]; then
    cat >&2 <<'EOF2'
warning: stdin is not a terminal, so xcodes cannot prompt for your Apple ID or 2FA code.
Run `make install-xcodes` from a regular terminal tab; command runners that do not
forward stdin will not work.
EOF2
fi

versions=($XCODE_VERSIONS)
for idx in "${!versions[@]}"; do
    version="${versions[idx]}"
    # Match "16.4" as well as "16.4.0".
    if printf '%s\n' "$installed" | grep -Eq "^${version//./\\.}(\\.0)?$"; then
        echo "Xcode $version already installed, skipping."
        continue
    fi
    echo "Installing Xcode $version ..."
    # Output is deliberately not captured: that would break xcodes' interactive prompts.
    if ! xcodes install "$version"; then
        echo "error: failed to install Xcode $version" >&2
        remaining=("${versions[@]:idx+1}")
        if ((${#remaining[@]} > 0)); then
            echo "Not attempted: ${remaining[*]}" >&2
        else
            echo "Not attempted: (none)" >&2
        fi
        echo "hint: if this was a sign-in or 2FA failure, rerun \`make install-xcodes\` in an interactive terminal (installed versions are skipped). If stored credentials are wrong, clear them with \`xcodes signout\` first." >&2
        exit 1
    fi
done
