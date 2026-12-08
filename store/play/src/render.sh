#!/usr/bin/env bash
# Renders the Play listing graphics into store/play/ from graphics.html.
# Needs chromium (or google-chrome-stable), rsvg-convert and ImageMagick's magick.
set -euo pipefail
cd "$(dirname "$0")"
OUT=..
BROWSER=$(command -v chromium || command -v google-chrome-stable)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

shoot() { # url width height out
  "$BROWSER" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --user-data-dir="$TMP/profile" --virtual-time-budget=3000 \
    --window-size="$2,$3" --screenshot="$4" "file://$PWD/graphics.html$1" >/dev/null 2>&1
}

# Icon: full square, no rounding or shadow (Play applies the mask). 32-bit PNG.
rsvg-convert -w 512 -h 512 ../../../assets/icon/app_icon.svg -o "$TMP/icon.png"
magick "$TMP/icon.png" -colorspace sRGB -alpha set PNG32:"$OUT/icon-512.png"

# Feature graphic: 24-bit PNG, no alpha.
shoot "?feature" 1024 500 "$TMP/feature.png"
magick "$TMP/feature.png" -crop 1024x500+0+0 +repage -background '#C67139' -alpha remove -alpha off PNG24:"$OUT/feature-graphic-1024x500.png"

# Phone screenshots: 1080x1920, 24-bit PNG, no alpha.
for i in 1 2 3 4 5 6; do
  shoot "?shot=$i" 1080 1920 "$TMP/shot.png"
  magick "$TMP/shot.png" -crop 1080x1920+0+0 +repage -background '#C67139' -alpha remove -alpha off PNG24:"$OUT/phone-$i.png"
done

for f in "$OUT"/icon-512.png "$OUT"/feature-graphic-1024x500.png "$OUT"/phone-*.png; do
  magick identify -format '%f %wx%h %[channels] %[colorspace]\n' "$f"
done
