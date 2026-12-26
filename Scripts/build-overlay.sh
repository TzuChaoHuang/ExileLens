#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "Generating Xcode project..."
xcodegen generate

DERIVED="$ROOT/dist/DerivedData"
APP_SRC=""
mkdir -p "$ROOT/dist"

echo "Building ExileLens (Release, arm64)..."
xcodebuild \
  -project "$ROOT/ExileLens.xcodeproj" \
  -scheme ExileLens \
  -configuration Release \
  -derivedDataPath "$DERIVED" \
  -arch arm64 \
  ARCHS=arm64 \
  EXCLUDED_ARCHS=x86_64 \
  ONLY_ACTIVE_ARCH=YES \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_ALLOWED=YES \
  build

APP_SRC="$DERIVED/Build/Products/Release/ExileLens.app"
if [[ ! -d "$APP_SRC" ]]; then
  echo "error: built app not found at $APP_SRC" >&2
  exit 1
fi

rm -rf "$ROOT/dist/ExileLens.app"
cp -R "$APP_SRC" "$ROOT/dist/ExileLens.app"

CHANNEL="$(/usr/libexec/PlistBuddy -c 'Print :ExileLensUpdateChannel' "$ROOT/dist/ExileLens.app/Contents/Info.plist")"
if [[ "$CHANNEL" == "develop" ]]; then
  "$ROOT/Scripts/sign-develop.sh" "$ROOT/dist/ExileLens.app"
elif [[ "$CHANNEL" == "release" ]]; then
  # Stable builds use the same fixed certificate so later stable updates keep Accessibility permission.
  # Fail instead of falling back to ad-hoc if that identity is unavailable.
  EXILELENS_REQUIRE_DEVELOP_SIGNING=1 "$ROOT/Scripts/sign-develop.sh" "$ROOT/dist/ExileLens.app"
else
  echo "error: unknown update channel ${CHANNEL:-missing}" >&2
  exit 1
fi

echo
echo "Built: $ROOT/dist/ExileLens.app"
file "$ROOT/dist/ExileLens.app/Contents/MacOS/ExileLens"
lipo -info "$ROOT/dist/ExileLens.app/Contents/MacOS/ExileLens"
codesign -dv --verbose=2 "$ROOT/dist/ExileLens.app" 2>&1 | sed -n '1,16p'
codesign -d -r- "$ROOT/dist/ExileLens.app" 2>&1
