#!/bin/bash
# Builds DesktopCat.app from MyApp/ and copies the sprite frames in.
#   ./build.sh          build
#   ./build.sh run      build and launch
set -euo pipefail
cd "$(dirname "$0")"

APP="build/DesktopCat.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Frames"

swiftc -O -whole-module-optimization \
    -target arm64-apple-macosx13.0 \
    MyApp/main.swift MyApp/CatPet.swift \
    -o "$APP/Contents/MacOS/DesktopCat" \
    -framework AppKit

cp Info.plist "$APP/Contents/Info.plist"
cp MyApp/Resources/Frames/*.png "$APP/Contents/Resources/Frames/"

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "built $APP"

if [ "${1:-}" = "run" ]; then
    pkill -x DesktopCat 2>/dev/null || true
    open "$APP"
fi
