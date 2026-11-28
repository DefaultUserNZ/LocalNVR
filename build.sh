#!/bin/bash
# Builds dist/LocalNVR.app and dist/LocalNVR-<version>-macOS.dmg from this folder.
# Uses only tools that ship with macOS (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(sed -n "s/^VERSION = '\(.*\)'/\1/p" app/server.py)
OUT=dist; APP="$OUT/LocalNVR.app"
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/app"

sed "s/__VERSION__/$VERSION/g" macos/Info.plist > "$APP/Contents/Info.plist"
cp macos/launcher.sh "$APP/Contents/MacOS/LocalNVR"; chmod +x "$APP/Contents/MacOS/LocalNVR"
cp icon/LocalNVR.icns "$APP/Contents/Resources/LocalNVR.icns"
rsync -a --exclude '__pycache__' --exclude '*.pyc' --exclude 'config.json' --exclude '*.log' \
  app/ "$APP/Contents/Resources/app/"
xattr -cr "$APP"
codesign --force --deep --sign - "$APP" 2>/dev/null || echo "note: codesign unavailable, app left unsigned"

# Disk image with a drag-to-Applications shortcut
STAGE=$(mktemp -d); cp -R "$APP" "$STAGE/"; ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "LocalNVR $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO \
  -ov "$OUT/LocalNVR-$VERSION-macOS.dmg"
rm -rf "$STAGE"
(cd "$OUT" && shasum -a 256 "LocalNVR-$VERSION-macOS.dmg" > "LocalNVR-$VERSION-macOS.dmg.sha256")
echo "Built $APP and $OUT/LocalNVR-$VERSION-macOS.dmg"
