#!/usr/bin/env bash
# Assemble a universal (arm64 + x86_64) MenuStats.app at the given path.
# Usage: scripts/build-app.sh <path/to/MenuStats.app>
# Set SKIP_BUILD=1 to reuse an existing release build.
# Writes only inside the source tree (.build) and the output path; needs no network.
set -euo pipefail

if [ "$#" -ne 1 ]; then
    echo "usage: $0 <path/to/MenuStats.app>" >&2
    exit 2
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$1"
FLAGS=(-c release --arch arm64 --arch x86_64)

cd "$ROOT"
if [ "${SKIP_BUILD:-0}" != "1" ]; then
    swift build "${FLAGS[@]}" --disable-sandbox
fi

BINARY="$(swift build "${FLAGS[@]}" --show-bin-path)/MenuStats"
if [ ! -x "$BINARY" ]; then
    echo "error: $BINARY not found (run without SKIP_BUILD=1)" >&2
    exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/MenuStats"
cp "$ROOT/Sources/MenuStats/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/packaging/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

codesign --force --deep --sign - "$APP"
echo "Built $APP"
