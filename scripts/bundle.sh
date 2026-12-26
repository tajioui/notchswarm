#!/bin/bash
# Builds build/Swarm.app (app + bundled swarm-hook), ad-hoc signed.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product Swarm >/dev/null
swift build -c release --product swarm-hook >/dev/null
BIN=$(swift build -c release --show-bin-path)
APP=build/Swarm.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN/Swarm" "$BIN/swarm-hook" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP/Contents/MacOS/swarm-hook" >/dev/null 2>&1
codesign --force --sign - "$APP" >/dev/null 2>&1
echo "$APP"
