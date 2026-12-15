#!/bin/bash
# Regenerates the README images in docs/images: SCRN's real windows over the example web pages in docs/demo.
# SCRN only takes pictures of its own windows, so nothing else on your screen is captured and no Screen Recording
# permission is needed. Its windows cover part of the screen for about 15 seconds while this runs.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build
OUT="docs/images"
mkdir -p "$OUT"
# Record the real SDK version, as scripts/build-app.sh does, so the controls look the same as in the app.
BIN=".build/doc-screenshots"
vtool -set-build-version macos 14.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace \
  -output "$BIN" "$(swift build --show-bin-path)/SCRN" 2>/dev/null
codesign --force -s - "$BIN" 2>/dev/null
"$BIN" --doc-screenshots docs/demo "$OUT"
