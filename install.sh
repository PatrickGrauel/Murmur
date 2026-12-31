#!/bin/bash
# Installs the latest release of Murmur into /Applications and opens it. Run it again to update.
set -euo pipefail

# Everything is in a function, so an interrupted download of this script runs nothing.
main() {
    local url="https://github.com/PatrickGrauel/Murmur/releases/latest/download/Murmur.zip"
    local installed="/Applications/Murmur.app"

    [[ "$(uname -s)" == "Darwin" ]] || fail "Murmur only runs on a Mac."
    # Asks for the hardware, because a Terminal running under Rosetta reports Intel.
    [[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" == "1" ]] || fail "Murmur needs a Mac with Apple silicon."
    local version
    version="$(sw_vers -productVersion)"
    local major minor
    IFS=. read -r major minor _ <<< "$version"
    (( major > 26 || (major == 26 && ${minor:-0} >= 1) )) || fail "Murmur needs macOS 26.1 or later. This Mac has $version."
    [[ -w /Applications ]] || fail "This account can't write to /Applications. Use an administrator account."

    TEMP="$(mktemp -d)"
    trap 'rm -rf "$TEMP"' EXIT
    echo "Downloading Murmur…"
    curl -fsSL "$url" -o "$TEMP/Murmur.zip"
    ditto -x -k "$TEMP/Murmur.zip" "$TEMP"

    # Only accept an intact app signed by the author's Apple developer team.
    codesign --verify --strict \
        -R='anchor apple generic and identifier "local.murmur.app" and certificate leaf[subject.OU] = "334ZBC7GBZ"' \
        "$TEMP/Murmur.app" || fail "The download is damaged or not signed by the author. Nothing was installed."

    if pkill -f "^$installed/Contents/MacOS/Murmur"; then sleep 1; fi
    rm -rf "$installed"
    ditto "$TEMP/Murmur.app" "$installed"
    open "$installed"
    echo "Installed. Look for the M-shaped icon in the menu bar, and allow the two permissions it asks for."
}

fail() {
    echo "$1" >&2
    exit 1
}

main
