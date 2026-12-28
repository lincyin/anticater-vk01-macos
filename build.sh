#!/bin/bash
# Build the Apple Silicon menu bar app with no external dependencies.
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$PWD"
SCRATCH="${DIALBAR_BUILD_DIR:-$ROOT/.build/native}"
DEST="${1:-$ROOT/dist}"
mkdir -p "$DEST"
DEST="$(cd "$DEST" && pwd)"
APP="$DEST/DialBar.app"
if [[ -L "$APP" ]] || { [[ -e "$APP" ]] && [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist" 2>/dev/null || true)" != "local.dialbar.vk01" ]]; }; then
    echo "Refusing to replace an unrelated app at $APP." >&2
    exit 1
fi
# Link against the installed SDK, independently of the minimum supported system.
# SwiftPM remains the package manifest and test runner.
mkdir -p "$SCRATCH"
BIN="$(mktemp -d "$SCRATCH/dialbar-XXXXXXXX")"
# File providers can add FinderInfo while a bundle is being assembled. Sign
# and verify the entire bundle in the local macOS temporary directory first.
STAGE="$(mktemp -d "$(getconf DARWIN_USER_TEMP_DIR)/DialBar-XXXXXXXX")"
PUBLISH=""
cleanup() {
    rm -rf "$STAGE" "$BIN"
    if [[ -n "$PUBLISH" ]]; then
        if [[ -e "$PUBLISH/prior.app" && ! -e "$APP" ]]; then
            mv "$PUBLISH/prior.app" "$APP" || return
        fi
        if [[ ! -e "$PUBLISH/prior.app" ]]; then rm -rf "$PUBLISH"; fi
    fi
}
trap cleanup EXIT
FLAGS=(-target arm64-apple-macosx14.0 -sdk "$(xcrun --sdk macosx --show-sdk-path)"
    -swift-version 5 -package-name DialBar -parse-as-library -whole-module-optimization -Osize)
xcrun swiftc "${FLAGS[@]}" -module-name DialCore -emit-module -emit-module-path "$BIN/DialCore.swiftmodule" \
    -emit-library -static Sources/DialCore/*.swift -o "$BIN/libDialCore.a"
xcrun swiftc "${FLAGS[@]}" -module-name DialBar -I "$BIN" -L "$BIN" -lDialCore \
    Sources/DialBar/*.swift -o "$BIN/DialBar"
NEW="$STAGE/DialBar.app"
mkdir -p "$NEW/Contents/MacOS" "$NEW/Contents/Resources"
install -m 755 "$BIN/DialBar" "$NEW/Contents/MacOS/DialBar"
install -m 644 Resources/Info.plist "$NEW/Contents/Info.plist"
install -m 644 LICENSE "$NEW/Contents/Resources/LICENSE"
install -m 644 Resources/AppIcon.icns "$NEW/Contents/Resources/AppIcon.icns"
for LANG_DIR in en.lproj zh-Hans.lproj; do
    STRINGS="Sources/DialCore/Resources/$LANG_DIR/Localizable.strings"
    plutil -lint "$STRINGS"
    mkdir -p "$NEW/Contents/Resources/$LANG_DIR"
    install -m 644 "$STRINGS" "$NEW/Contents/Resources/$LANG_DIR/Localizable.strings"
done
plutil -lint "$NEW/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$NEW"
codesign --verify --strict --verbose=2 "$NEW"
[[ "$(lipo -archs "$NEW/Contents/MacOS/DialBar")" = arm64 ]]
PUBLISH="$(mktemp -d "$DEST/.dialbar-stage-XXXXXXXX")"
if [[ $# -eq 0 ]]; then
    VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$NEW/Contents/Info.plist")"
    ZIP="DialBar-$VERSION-arm64.zip"
    ditto -c -k --norsrc --noextattr --noacl --keepParent "$NEW" "$PUBLISH/$ZIP"
    ditto -x -k "$PUBLISH/$ZIP" "$STAGE/extracted"
    codesign --verify --strict "$STAGE/extracted/DialBar.app"
    diff -qr "$NEW" "$STAGE/extracted/DialBar.app"
    mv -f "$PUBLISH/$ZIP" "$DEST/$ZIP"
    echo "Archive  $DEST/$ZIP"
fi
ditto --norsrc --noextattr --noacl "$NEW" "$PUBLISH/DialBar.app"
diff -qr "$NEW" "$PUBLISH/DialBar.app"
codesign --verify "$PUBLISH/DialBar.app"
if [[ -e "$APP" ]]; then mv "$APP" "$PUBLISH/prior.app"; fi
mv "$PUBLISH/DialBar.app" "$APP"
if ! codesign --verify --strict "$APP" 2>"$STAGE/check.log"; then
    if grep -q 'resource fork, Finder information' "$STAGE/check.log" &&
        codesign --verify "$APP" && diff -qr "$NEW" "$APP"; then
        echo "The destination added Finder metadata. Use an unsynced directory to run the app." >&2
    else
        cat "$STAGE/check.log" >&2
        mv "$APP" "$PUBLISH/failed.app"
        exit 1
    fi
fi
if [[ -e "$PUBLISH/prior.app" ]]; then rm -rf "$PUBLISH/prior.app"; fi
echo "Ready  $APP"
