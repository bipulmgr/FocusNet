#!/usr/bin/env bash
# Rebuilds every Play Store asset in store/, plus the iOS and web app icons.
# Needs Flutter, Node with Playwright (Chromium) and ImageMagick.
set -euo pipefail
cd "$(dirname "$0")/../.."
im() { if command -v magick >/dev/null; then magick "$@"; else convert "$@"; fi; }

# 1. Screenshots: the real screens rendered by widget tests.
FOCUSNET_SCREENSHOTS=1 flutter test test/store --update-goldens

# 2. Icon (icon.svg) and feature graphic (feature.html, which uses the icon).
node store/source/render.js
im store/source/icon_1024.png -resize 512x512 store/icon_512.png
node store/source/render.js
im store/source/feature_raw.png -background white -alpha remove -alpha off PNG24:store/feature_graphic_1024x500.png

# 3. Play wants screenshots without alpha.
for f in store/screenshots/*/*.png; do
  im "$f" -background white -alpha remove -alpha off "PNG24:$f"
done

# 4. iOS and web icons from the same master (the Android launcher icon is
#    the adaptive vector in android/app/src/main/res).
ios=ios/Runner/Assets.xcassets/AppIcon.appiconset
for f in "$ios"/Icon-App-*.png; do
  size=$(basename "$f" .png | sed -E 's/Icon-App-([0-9.]+)x[0-9.]+@([0-9])x/\1 \2/' | awk '{printf "%d", $1*$2}')
  im store/source/icon_1024.png -resize "${size}x${size}" -alpha off "PNG24:$f"
done
for s in 192 512; do
  im store/source/icon_1024.png -resize ${s}x${s} web/icons/Icon-$s.png
  im store/source/icon_1024.png -resize ${s}x${s} web/icons/Icon-maskable-$s.png
done
im store/source/icon_1024.png -resize 32x32 web/favicon.png

rm store/source/feature_raw.png store/source/icon_1024.png
