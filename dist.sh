#!/bin/bash
# Builds the two things you hand to people:
#   dist/DesktopCat-macOS.zip     DesktopCat.app
#   dist/DesktopCat-Windows.zip   DesktopCat.exe + Frames/
# Needs Xcode's swiftc and the .NET SDK (brew install --cask dotnet-sdk).
set -euo pipefail
cd "$(dirname "$0")"

DIST="dist"
SRC="Walking Cat"
mkdir -p "$DIST"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

# --- macOS: the app bundle, universal so it runs on Apple Silicon and Intel
APP="$STAGE/DesktopCat.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Frames"
# (one swiftc call per slice, then lipo: passing both -target flags at once
# silently keeps only the last one)
for arch in arm64 x86_64; do
    swiftc -O -whole-module-optimization \
        -target "$arch-apple-macosx13.0" \
        "$SRC/main.swift" "$SRC/CatPet.swift" "$SRC/BallToy.swift" "$SRC/BirdToy.swift" \
        -o "$STAGE/DesktopCat-$arch" \
        -framework AppKit
done
lipo -create "$STAGE/DesktopCat-arm64" "$STAGE/DesktopCat-x86_64" \
    -output "$APP/Contents/MacOS/DesktopCat"
cp Info.plist "$APP/Contents/Info.plist"
cp "$SRC"/Resources/Frames/*.png "$APP/Contents/Resources/Frames/"
cp "$SRC/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
# --norsrc: no ._ sidecar entries, so the zip also unpacks cleanly with plain unzip
ditto -c -k --keepParent --norsrc "$APP" "$STAGE/DesktopCat-macOS.zip"

# --- Windows: one exe + the frames, cross-compiled against .NET Framework 4.8,
# which every Windows 10/11 already has, so nothing to install there
WIN="$STAGE/Windows"
mkdir -p "$WIN/Frames"
cp "$SRC"/Resources/Frames/*.png "$WIN/Frames/"
dotnet build "Windows/DesktopCat.csproj" -c Release -v q -nologo \
    -p:BaseIntermediateOutputPath="$STAGE/obj/" -o "$WIN"
(cd "$WIN" && zip -qr "$STAGE/DesktopCat-Windows.zip" .)

cp "$STAGE/DesktopCat-macOS.zip" "$STAGE/DesktopCat-Windows.zip" "$DIST/"
ls -lh "$DIST"
