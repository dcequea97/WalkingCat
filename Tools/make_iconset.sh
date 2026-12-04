#!/bin/bash
# Turns the 1024px master icon into the .icns the app bundle ships.
#   Tools/make_iconset.sh [master.png] [out.icns]
set -euo pipefail
cd "$(dirname "$0")/.."

MASTER="${1:-Sheets/app-icon.png}"
OUT="${2:-Walking Cat/Resources/AppIcon.icns}"
SET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$SET"

sips -z 16 16     "$MASTER" --out "$SET/icon_16x16.png"      >/dev/null
sips -z 32 32     "$MASTER" --out "$SET/icon_16x16@2x.png"   >/dev/null
sips -z 32 32     "$MASTER" --out "$SET/icon_32x32.png"      >/dev/null
sips -z 64 64     "$MASTER" --out "$SET/icon_32x32@2x.png"   >/dev/null
sips -z 128 128   "$MASTER" --out "$SET/icon_128x128.png"    >/dev/null
sips -z 256 256   "$MASTER" --out "$SET/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$MASTER" --out "$SET/icon_256x256.png"    >/dev/null
sips -z 512 512   "$MASTER" --out "$SET/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$MASTER" --out "$SET/icon_512x512.png"    >/dev/null
sips -z 1024 1024 "$MASTER" --out "$SET/icon_512x512@2x.png" >/dev/null

iconutil -c icns "$SET" -o "$OUT"
echo "wrote $OUT"
