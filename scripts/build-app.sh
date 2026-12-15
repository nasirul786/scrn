#!/bin/bash
# Builds SCRN.app into ./build using SwiftPM (no Xcode required).
# Usage: scripts/build-app.sh [--install | --release]
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/SCRN"

APP="build/SCRN.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/SCRN"
# SwiftPM records the minimum macOS as the SDK version, which makes macOS show the pre-Liquid Glass controls.
# Record the SDK that was really used.
vtool -set-build-version macos 14.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace \
  -output "$APP/Contents/MacOS/SCRN" "$APP/Contents/MacOS/SCRN" 2>/dev/null
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then cp Resources/AppIcon.icns "$APP/Contents/Resources/"; fi

# Ad-hoc sign, but make the designated requirement the bundle identifier (not this build's hash),
# so macOS keeps the Screen Recording permission across rebuilds.
codesign --force --deep -s - -r='designated => identifier "com.scrn.app"' "$APP"
echo "Built $APP"

# `scripts/build-app.sh --release` also packs the app for a GitHub release: a disk image to install from, and a zip.
if [ "${1:-}" = "--release" ]; then
  VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
  ZIP="build/SCRN-$VERSION.zip"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "Packed $ZIP"

  # The disk image holds SCRN next to a link to Applications: drag one onto the other to install.
  DMG="build/SCRN-$VERSION.dmg"
  STAGE="$(mktemp -d)"
  trap 'rm -rf "$STAGE"' EXIT
  cp -R "$APP" "$STAGE/SCRN.app"
  ln -s /Applications "$STAGE/Applications"
  rm -f "$DMG"
  hdiutil create -quiet -volname "SCRN $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"
  echo "Packed $DMG"
fi

# `scripts/build-app.sh --install` also copies the app to ~/Applications and (re)launches it.
if [ "${1:-}" = "--install" ]; then
  DEST="$HOME/Applications"
  mkdir -p "$DEST"
  pkill -x SCRN || true
  rm -rf "$DEST/SCRN.app"
  cp -R "$APP" "$DEST/SCRN.app"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST/SCRN.app" >/dev/null 2>&1 || true
  echo "Installed $DEST/SCRN.app"
fi
