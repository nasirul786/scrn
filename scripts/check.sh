#!/bin/bash
# Runs `swift build` or `swift test` and prints only diagnostics + summary.
# Usage: scripts/check.sh build|test
cd "$(dirname "$0")/.."
LOG=".build/check-$1.log"
mkdir -p .build
EXTRA=()
# Command Line Tools ship the Swift Testing macro plugin in a subfolder SwiftPM doesn't search.
PLUGIN=/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib
if [ "$1" = test ] && [ -f "$PLUGIN" ]; then EXTRA=(-Xswiftc -load-plugin-library -Xswiftc "$PLUGIN"); fi
swift "$1" "${EXTRA[@]}" > "$LOG" 2>&1; rc=$?
grep -E "error:|warning: .*\.swift|✘|passed after|failed after|Build complete" "$LOG" | grep -v "swift-frontend\|search path" | sed 's/\x1b\[[0-9;]*m//g' | cut -c1-300 | sort -u | head -40
echo "exit=$rc"
exit $rc
