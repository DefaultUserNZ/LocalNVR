#!/bin/bash
# Builds dist/LocalNVR.app and dist/LocalNVR-<version>-macOS.dmg.
#  - With Xcode installed: a native universal (Apple Silicon + Intel) Swift app
#    from macos/LocalNVR.xcodeproj.
#  - Without Xcode: a lightweight script-launcher app (opens in Chrome/Safari).
# Signing: ad hoc by default (runs on the Mac that built it). To sign for other Macs,
# set these (or put them in a git-ignored sign.local file next to this script):
#   LOCALNVR_SIGN_ID="Developer ID Application: Your Name (TEAMID)"
#   LOCALNVR_NOTARY_PROFILE=<profile>   # from: xcrun notarytool store-credentials <profile>
# With LOCALNVR_SIGN_ID the app is signed with the hardened runtime; with a notary profile
# too, the DMG is also signed, notarised by Apple and stapled.
set -euo pipefail
cd "$(dirname "$0")"
[ -f sign.local ] && . ./sign.local
SIGN_ID="${LOCALNVR_SIGN_ID:-}"; NOTARY="${LOCALNVR_NOTARY_PROFILE:-}"
if [ -n "$SIGN_ID" ] && ! security find-identity -v -p codesigning | grep -qF "\"$SIGN_ID\""; then
  echo "refusing: signing identity not in keychain: $SIGN_ID" >&2; exit 1
fi
VERSION=$(sed -n "s/^VERSION = '\(.*\)'/\1/p" app/server.py)
OUT=dist; WORK=build.noindex; APP="$WORK/LocalNVR.app"
rm -rf "$OUT" "$WORK/LocalNVR.app"; mkdir -p "$OUT" "$WORK"
find app -name __pycache__ -type d -prune -exec rm -rf {} +

if xcodebuild -version >/dev/null 2>&1; then
  echo "Building native app $VERSION with Xcode…"
  xcodebuild -quiet -project macos/LocalNVR.xcodeproj -scheme LocalNVR -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath "$WORK/DerivedData" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    MARKETING_VERSION="$VERSION" build
  ditto "$WORK/Xcode/Release/LocalNVR.app" "$APP"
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
if [ -n "$SIGN_ID" ]; then
  echo "Signing with $SIGN_ID…"
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
  codesign --verify --strict --verbose=1 "$APP"
else
  codesign --force --deep --sign - "$APP"
fi

# Never ship anyone's settings
if find "$APP" -name config.json -o -name '*.log' | grep -q .; then echo "refusing: settings/log in bundle" >&2; exit 1; fi

STAGE=$(mktemp -d); ditto "$APP" "$STAGE/LocalNVR.app"; ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "LocalNVR $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO \
  -ov "$OUT/LocalNVR-$VERSION-macOS.dmg"
rm -rf "$STAGE"
DMG="$OUT/LocalNVR-$VERSION-macOS.dmg"
if [ -n "$SIGN_ID" ] && [ -n "$NOTARY" ]; then
  codesign --force --timestamp --sign "$SIGN_ID" "$DMG"
  echo "Notarising with Apple (usually a few minutes)…"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY" --wait
  xcrun stapler staple "$DMG"
  spctl -a -t open --context context:primary-signature -v "$DMG"
elif [ -n "$SIGN_ID" ]; then
  echo "Note: not notarised (no LOCALNVR_NOTARY_PROFILE); other Macs will warn on first open." >&2
fi
(cd "$OUT" && shasum -a 256 "LocalNVR-$VERSION-macOS.dmg" > "LocalNVR-$VERSION-macOS.dmg.sha256")
# Only the DMG is kept: unregister and delete the built app copies so they
# don't appear as extra "LocalNVR" apps in Launchpad/Spotlight.
LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for a in "$APP" "$WORK/Xcode/Release/LocalNVR.app" "$WORK/Xcode/Debug/LocalNVR.app"; do
  [ -d "$a" ] && { "$LSREG" -u "$a" 2>/dev/null || true; rm -rf "$a"; }
done
echo "Built $OUT/LocalNVR-$VERSION-macOS.dmg"
echo "Install: open the DMG and drag LocalNVR to Applications (or: ditto from the mounted DMG)."
