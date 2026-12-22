#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ ! -d "$ROOT/POE2NativeOverlay.xcodeproj" ]]; then
  echo "Generating Xcode project..."
  xcodegen generate
fi

DERIVED="$ROOT/dist/DerivedData"
APP_SRC=""
mkdir -p "$ROOT/dist"

echo "Building POE2NativeOverlay (Release, arm64)..."
xcodebuild \
  -project "$ROOT/POE2NativeOverlay.xcodeproj" \
  -scheme POE2NativeOverlay \
  -configuration Release \
  -derivedDataPath "$DERIVED" \
  -arch arm64 \
  ARCHS=arm64 \
  EXCLUDED_ARCHS=x86_64 \
  ONLY_ACTIVE_ARCH=YES \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_ALLOWED=YES \
  build

APP_SRC="$DERIVED/Build/Products/Release/POE2NativeOverlay.app"
if [[ ! -d "$APP_SRC" ]]; then
  echo "error: built app not found at $APP_SRC" >&2
  exit 1
fi

rm -rf "$ROOT/dist/POE2NativeOverlay.app"
cp -R "$APP_SRC" "$ROOT/dist/POE2NativeOverlay.app"
codesign --force --sign - --timestamp=none "$ROOT/dist/POE2NativeOverlay.app"

echo
echo "Built: $ROOT/dist/POE2NativeOverlay.app"
file "$ROOT/dist/POE2NativeOverlay.app/Contents/MacOS/POE2NativeOverlay"
lipo -info "$ROOT/dist/POE2NativeOverlay.app/Contents/MacOS/POE2NativeOverlay"
codesign -dv --verbose=2 "$ROOT/dist/POE2NativeOverlay.app" 2>&1 | sed -n '1,16p'
