#!/bin/bash
# Builds build/Murmur.zip for customers: signed with Developer ID, notarized by Apple and stapled.
# docs/BUILDING.md has the one-time setup.
set -euo pipefail
cd "$(dirname "$0")"

PROFILE="${MURMUR_NOTARY_PROFILE:-murmur-notary}"
APP="build/Murmur.app"
ZIP="build/Murmur.zip"

fail() {
    echo "$1" >&2
    exit 1
}

# Both checks come before the build, so a missing setup step shows up at once.
IDENTITY="$(security find-identity -v -p codesigning | awk '/"Developer ID Application:/ { print $2; exit }')"
[[ -n "$IDENTITY" ]] || fail "No Developer ID Application certificate found. See docs/BUILDING.md."
xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null \
    || fail "Can't sign in to Apple's notary service with the profile \"$PROFILE\". See docs/BUILDING.md."

rm -f "$ZIP"
MURMUR_SIGN_IDENTITY="$IDENTITY" MURMUR_TIMESTAMP=1 ./build.sh

TEMP="$(mktemp -d)"
trap 'rm -rf "$TEMP"' EXIT
ditto -c -k --keepParent "$APP" "$TEMP/upload.zip"

echo "Waiting for Apple to notarize Murmur. This usually takes a few minutes…"
xcrun notarytool submit "$TEMP/upload.zip" --keychain-profile "$PROFILE" --wait \
    --output-format json > "$TEMP/result.json" || { cat "$TEMP/result.json" >&2; fail "The upload failed."; }
# A rejected app isn't an error to notarytool, so read the status.
STATUS="$(plutil -extract status raw -o - "$TEMP/result.json")"
if [[ "$STATUS" != "Accepted" ]]; then
    xcrun notarytool log "$(plutil -extract id raw -o - "$TEMP/result.json")" --keychain-profile "$PROFILE" >&2 || true
    fail "Apple didn't accept the app: $STATUS"
fi

# Stapling lets a Mac check the app without internet. The zip is made after it, to include the ticket.
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose "$APP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Ready to publish: $ZIP"
