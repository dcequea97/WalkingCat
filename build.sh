#!/bin/bash
# Builds DesktopCat.app from "Walking Cat/" and copies the sprite frames in.
#   ./build.sh          build
#   ./build.sh run      build and launch
set -euo pipefail
cd "$(dirname "$0")"

SRC="Walking Cat"
APP="build/DesktopCat.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Frames"

ARCH="$(uname -m)"
swiftc -O -whole-module-optimization \
    -target "${ARCH}-apple-macosx13.0" \
    "$SRC/main.swift" "$SRC/CatPet.swift" "$SRC/BallToy.swift" "$SRC/BirdToy.swift" \
    -o "$APP/Contents/MacOS/DesktopCat" \
    -framework AppKit

cp Info.plist "$APP/Contents/Info.plist"
rm -f "$APP/Contents/Resources/Frames/"*.png
cp "$SRC"/Resources/Frames/*.png "$APP/Contents/Resources/Frames/"
cp "$SRC/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "built $APP"

if [ "${1:-}" = "run" ]; then
    pkill -x DesktopCat 2>/dev/null || true
    open "$APP"
fi
