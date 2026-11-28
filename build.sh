#!/bin/bash
# Builds dist/LocalNVR.app and dist/LocalNVR-<version>-macOS.dmg.
#  - With Xcode installed: a native universal (Apple Silicon + Intel) Swift app
#    from macos/LocalNVR.xcodeproj.
#  - Without Xcode: a lightweight script-launcher app (opens in Chrome/Safari).
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(sed -n "s/^VERSION = '\(.*\)'/\1/p" app/server.py)
OUT=dist; WORK=build.noindex; APP="$WORK/LocalNVR.app"
rm -rf "$OUT" "$WORK/LocalNVR.app"; mkdir -p "$OUT" "$WORK"
find app -name __pycache__ -type d -prune -exec rm -rf {} +

if xcodebuild -version >/dev/null 2>&1; then
  echo "Building native app $VERSION with Xcode…"
  xcodebuild -quiet -project macos/LocalNVR.xcodeproj -scheme LocalNVR -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath "$WORK/DerivedData" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    MARKETING_VERSION="$VERSION" build
  ditto "$WORK/DerivedData/Build/Products/Release/LocalNVR.app" "$APP"
else
  echo "Xcode not found: building script-launcher app $VERSION…"
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/app"
  sed "s/__VERSION__/$VERSION/g" macos/Info.plist > "$APP/Contents/Info.plist"
  cp macos/launcher.sh "$APP/Contents/MacOS/LocalNVR"; chmod +x "$APP/Contents/MacOS/LocalNVR"
  cp icon/LocalNVR.icns "$APP/Contents/Resources/LocalNVR.icns"
  rsync -a --exclude '__pycache__' --exclude '*.pyc' --exclude 'config.json' --exclude '*.log' \
    app/ "$APP/Contents/Resources/app/"
fi
xattr -cr "$APP"
codesign --force --deep --sign - "$APP"

# Never ship anyone's settings
if find "$APP" -name config.json -o -name '*.log' | grep -q .; then echo "refusing: settings/log in bundle" >&2; exit 1; fi

STAGE=$(mktemp -d); ditto "$APP" "$STAGE/LocalNVR.app"; ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "LocalNVR $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO \
  -ov "$OUT/LocalNVR-$VERSION-macOS.dmg"
rm -rf "$STAGE"
(cd "$OUT" && shasum -a 256 "LocalNVR-$VERSION-macOS.dmg" > "LocalNVR-$VERSION-macOS.dmg.sha256")
# Only the DMG is kept: unregister and delete the built app copies so they
# don't appear as extra "LocalNVR" apps in Launchpad/Spotlight.
LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for a in "$APP" "$WORK/DerivedData/Build/Products/Release/LocalNVR.app"; do
  [ -d "$a" ] && { "$LSREG" -u "$a" 2>/dev/null || true; rm -rf "$a"; }
done
echo "Built $OUT/LocalNVR-$VERSION-macOS.dmg"
echo "Install: open the DMG and drag LocalNVR to Applications (or: ditto from the mounted DMG)."
