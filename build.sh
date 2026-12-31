#!/bin/bash
# Builds build/Murmur.app. Pass --install to also copy it to /Applications.
set -euo pipefail
cd "$(dirname "$0")"

# A stable certificate keeps macOS permissions valid across rebuilds, so there is
# deliberately no ad-hoc fallback. Set MURMUR_SIGN_IDENTITY to pick a specific one.
IDENTITY="${MURMUR_SIGN_IDENTITY:-$(security find-identity -v -p codesigning \
    | awk '/"Apple Development:/ { print $2; exit }')}"
if [[ -z "$IDENTITY" ]]; then
    echo "No Apple Development certificate found. Create one in Xcode > Settings > Accounts." >&2
    exit 1
fi

swift build -c release --product Murmur
APP="build/Murmur.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Murmur" "$APP/Contents/MacOS/Murmur"
cp Resources/Info.plist "$APP/Contents/Info.plist"
xcrun actool Resources/AppIcon.icon --compile "$APP/Contents/Resources" --app-icon AppIcon \
    --platform macosx --minimum-deployment-target 26.1 \
    --output-partial-info-plist .build/icon.plist --output-format human-readable-text >/dev/null
# The hardened runtime is required for notarization. Development builds use it too, so problems show up early.
TIMESTAMP="--timestamp=none"
if [[ -n "${MURMUR_TIMESTAMP:-}" ]]; then TIMESTAMP="--timestamp"; fi
codesign --force --options runtime --entitlements Resources/Murmur.entitlements "$TIMESTAMP" \
    --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    INSTALLED="/Applications/Murmur.app"
    # Quit a running copy first, so the next launch uses the new build.
    if pkill -f "^$INSTALLED/Contents/MacOS/Murmur"; then
        sleep 1
        echo "Quit the running copy"
    fi
    rm -rf "$INSTALLED"
    cp -R "$APP" "$INSTALLED"
    echo "Installed $INSTALLED"
fi
