#!/bin/bash
# Regenerates the README images in docs/images from SCRN's real windows (debug build).
# Nothing is captured from your screen, so no Screen Recording permission is needed.
# A few SCRN windows flash on screen while it runs.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build
OUT="docs/images"
mkdir -p "$OUT"
"$(swift build --show-bin-path)/SCRN" --doc-screenshots "$OUT"
