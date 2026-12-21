#!/usr/bin/env bash
# Renders the App Store graphics into store/appstore/ from graphics.html.
#   1. flutter test store/appstore/src/capture_test.dart   (real app screens)
#   2. store/appstore/src/render.sh                        (this script)
# Needs chromium (or google-chrome-stable) and ImageMagick's magick.
set -euo pipefail
cd "$(dirname "$0")"
OUT=..
BROWSER=$(command -v chromium || command -v google-chrome-stable)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

shoot() { # query width height out
  "$BROWSER" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --user-data-dir="$TMP/profile" --virtual-time-budget=4000 \
    --window-size="$2,$3" --screenshot="$4" "file://$PWD/graphics.html$1" >/dev/null 2>&1
  # App Store art can't have an alpha channel: flatten to 24-bit.
  magick "$4" -crop "$2x$3+0+0" +repage -background '#C67139' -alpha remove -alpha off PNG24:"$4"
}

for i in 1 2 3 4 5 6; do
  shoot "?shot=$i" 1320 2868 "$OUT/iphone-6.9-$i.png"
done
shoot "?header" 3840 1646 "$OUT/header-3840x1646.png"
shoot "?search" 3840 2560 "$OUT/search-3840x2560.png"

for f in "$OUT"/*.png; do
  magick identify -format '%f %wx%h %[channels]\n' "$f"
done
