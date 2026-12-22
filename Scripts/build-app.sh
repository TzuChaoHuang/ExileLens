#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

ARCH="${ARCH:-arm64}"
CONFIG="${CONFIG:-release}"
APP_NAME="POE2CopyProbe"
DIST="$ROOT/dist"
APP="$DIST/${APP_NAME}.app"
CONTENTS="$APP/Contents"
MACOS="$CONTENTS/MacOS"

echo "Building ${APP_NAME} (${CONFIG}, ${ARCH})..."
swift build -c "$CONFIG" --arch "$ARCH"

BIN_DIR="$(swift build -c "$CONFIG" --arch "$ARCH" --show-bin-path)"
BIN="$BIN_DIR/$APP_NAME"

if [[ ! -x "$BIN" ]]; then
  echo "error: built binary not found at $BIN" >&2
  exit 1
fi

rm -rf "$APP"
mkdir -p "$MACOS" "$CONTENTS/Resources"
cp "$BIN" "$MACOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$CONTENTS/Info.plist"
printf 'APPL????' > "$CONTENTS/PkgInfo"

# Ad-hoc sign so TCC can identify the bundle on the tester's Mac.
codesign --force --sign - --timestamp=none "$APP"

echo
echo "Built: $APP"
file "$MACOS/$APP_NAME"
lipo -info "$MACOS/$APP_NAME" || true
codesign -dv --verbose=2 "$APP" 2>&1 | sed -n '1,20p'
