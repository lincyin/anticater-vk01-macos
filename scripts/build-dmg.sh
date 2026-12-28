#!/bin/bash
# Build the disk image on macOS after running ./build.sh.
# python3 -m venv .build/dmg-env
# .build/dmg-env/bin/python -m pip install ds-store==1.3.1 mac-alias==2.2.2
# PATH="$PWD/.build/dmg-env/bin:$PATH" ./scripts/build-dmg.sh [output-directory]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist")"
BASE="DialBar-$VERSION-arm64"
ZIP="$ROOT/dist/$BASE.zip"
OUTPUT="${1:-$ROOT/dist}"
[[ -f "$ZIP" ]] || { echo "Run ./build.sh first to create $ZIP" >&2; exit 1; }
python3 -B -c 'import ds_store' || { echo "Install the packaging tools listed in scripts/build-dmg.sh." >&2; exit 1; }
mkdir -p "$OUTPUT"
OUTPUT="$(cd "$OUTPUT" && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/DialBar-dmg-XXXXXXXX")"
MOUNT="$WORK/volume"
IMAGE="$WORK/source.dmg"
FINAL="$WORK/$BASE.dmg"
cleanup() {
    # Never remove files from an attached volume, even if detaching fails.
    if [[ -d "$MOUNT" ]]; then
        if /usr/bin/stat -f '%d' "$MOUNT" | grep -qx "$(/usr/bin/stat -f '%d' "$WORK")"; then
            rmdir "$MOUNT" || return
        else
            hdiutil detach -quiet "$MOUNT" || return
        fi
    fi
    rm -f "$IMAGE" "$FINAL"
    rmdir "$WORK" 2>/dev/null || true
}
trap cleanup EXIT

# Extract directly onto a local disk image so cloud sync cannot attach metadata
# to the signed app. No Finder automation, re-signing or permission changes.
hdiutil create -quiet -size 16m -fs HFS+ -volname DialBar -layout SPUD "$IMAGE"
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$MOUNT" "$IMAGE"
ditto -x -k "$ZIP" "$MOUNT"
codesign --verify --strict "$MOUNT/DialBar.app"
ln -s /Applications "$MOUNT/Applications"
python3 -B - "$MOUNT" <<'PY'
import pathlib
import sys
from ds_store import DSStore

with DSStore.open(str(pathlib.Path(sys.argv[1]) / ".DS_Store"), "w+") as store:
    store["."]["vSrn"] = ("long", 1)
    store["."]["vstl"] = ("type", b"icnv")
    store["."]["bwsp"] = {
        "WindowBounds": "{{180, 180}, {540, 260}}",
        "ShowToolbar": False, "ShowSidebar": False, "ShowStatusBar": False,
        "ShowPathbar": False, "ShowTabView": False, "ContainerShowSidebar": False,
        "SidebarWidth": 0,
    }
    store["."]["icvp"] = {
        "viewOptionsVersion": 1, "arrangeBy": "none", "backgroundType": 0,
        "iconSize": 112.0, "textSize": 13.0, "labelOnBottom": True,
        "gridSpacing": 120.0, "gridOffsetX": 0.0, "gridOffsetY": 0.0,
        "showIconPreview": False, "showItemInfo": False,
    }
    store["DialBar.app"]["Iloc"] = (135, 108)
    store["Applications"]["Iloc"] = (405, 108)
PY
hdiutil detach -quiet "$MOUNT"
hdiutil convert -quiet "$IMAGE" -format UDZO -imagekey zlib-level=9 -o "$FINAL"
hdiutil verify "$FINAL"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$MOUNT" "$FINAL"
codesign --verify --strict --verbose=2 "$MOUNT/DialBar.app"
[[ "$(lipo -archs "$MOUNT/DialBar.app/Contents/MacOS/DialBar")" == arm64 ]]
python3 -B - "$MOUNT" "$ZIP" "$VERSION" <<'PY'
import os
from pathlib import Path
import plistlib
import sys
import zipfile
from ds_store import DSStore

volume = Path(sys.argv[1])
app = volume / "DialBar.app"
if {p.name for p in volume.iterdir() if not p.name.startswith(".")} != {"Applications", "DialBar.app"}:
    sys.exit("Unexpected visible contents on the disk image.")
if os.readlink(volume / "Applications") != "/Applications":
    sys.exit("Incorrect Applications shortcut.")
with DSStore.open(str(volume / ".DS_Store"), "r") as store:
    if (store["."]["vstl"] != (b"type", b"icnv") or
            store["DialBar.app"]["Iloc"] != (135, 108) or
            store["Applications"]["Iloc"] != (405, 108)):
        sys.exit("The Finder layout could not be verified.")
info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
if info["CFBundleIdentifier"] != "local.dialbar.vk01" or info["CFBundleShortVersionString"] != sys.argv[3]:
    sys.exit("Unexpected app identifier or version.")
# Compare every signed resource, including the executable and CodeResources.
with zipfile.ZipFile(sys.argv[2]) as archive:
    names = {f.filename for f in archive.infolist() if not f.is_dir()}
    paths = [app, *app.rglob("*")]
    if any(p.is_symlink() for p in paths) or {str(p.relative_to(volume)) for p in paths if p.is_file()} != names:
        sys.exit("The app file list differs from the ZIP.")
    for name in names:
        if (volume / name).read_bytes() != archive.read(name):
            sys.exit(f"File differs from the ZIP: {name}")
print(f"Verified the Applications shortcut, Finder layout and {len(names)} identical files.")
PY
hdiutil detach -quiet "$MOUNT"
mv -f "$FINAL" "$OUTPUT/$BASE.dmg"
echo "Ready  $OUTPUT/$BASE.dmg"
