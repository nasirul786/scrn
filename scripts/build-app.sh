#!/bin/bash
# Builds SCRN.app into ./build using SwiftPM (no Xcode required).
# Usage: scripts/build-app.sh [--install | --zip]
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/SCRN"

APP="build/SCRN.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/SCRN"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then cp Resources/AppIcon.icns "$APP/Contents/Resources/"; fi

# Ad-hoc sign, but make the designated requirement the bundle identifier (not this build's hash),
# so macOS keeps the Screen Recording permission across rebuilds.
codesign --force --deep -s - -r='designated => identifier "com.scrn.app"' "$APP"
echo "Built $APP"

# `scripts/build-app.sh --zip` also packs build/SCRN-<version>.zip for a GitHub release.
if [ "${1:-}" = "--zip" ]; then
  VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
  ZIP="build/SCRN-$VERSION.zip"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "Packed $ZIP"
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
