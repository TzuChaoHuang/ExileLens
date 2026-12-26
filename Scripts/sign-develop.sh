#!/bin/bash
# Sign an ExileLens.app with the fixed ExileLens Develop Signing certificate.
# Develop and stable builds both use this identity so later updates keep Accessibility permission.
# The private key is never read from the repository. Provide it through the
# login keychain, or with EXILELENS_DEVELOP_SIGNING_KEY pointing at a key file
# outside this repository.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-}"
CERT="$ROOT/Signing/exilelens-develop.crt"
IDENTITY_NAME="ExileLens Develop Signing"
IDENTITY_SHA1="DE0854E781B21B1D9035D4437386542501047710"
CERT_SHA256="31D3903D08BEF99A50CFFD27CADAB5317EA33C1C595C0EC7C16C16802D244F16"
BUNDLE_ID="local.poe2.nativeoverlay"
REQUIREMENT="designated => identifier \"$BUNDLE_ID\" and certificate leaf = H\"de0854e781b21b1d9035d4437386542501047710\""

if [[ -z "$APP" || ! -d "$APP" ]]; then
  echo "error: sign-develop.sh needs the path to ExileLens.app" >&2
  exit 1
fi

if [[ ! -f "$CERT" ]]; then
  echo "error: missing public certificate at $CERT" >&2
  exit 1
fi

actual_fp="$(openssl x509 -in "$CERT" -noout -fingerprint -sha256 | awk -F= '{print $2}' | tr -d ':')"
if [[ "$actual_fp" != "$CERT_SHA256" ]]; then
  echo "error: Signing/exilelens-develop.crt does not match the expected develop certificate" >&2
  exit 1
fi

KEYCHAIN_ARGS=()
TEMP_DIR=""
ORIGINAL_KEYCHAINS=""

cleanup() {
  if [[ -n "$ORIGINAL_KEYCHAINS" ]]; then
    # shellcheck disable=SC2086
    security list-keychains -d user -s $ORIGINAL_KEYCHAINS >/dev/null 2>&1 || true
  fi
  if [[ -n "$TEMP_DIR" ]]; then
    security delete-keychain "$TEMP_DIR/develop.keychain-db" >/dev/null 2>&1 || true
    rm -rf "$TEMP_DIR"
  fi
}
trap cleanup EXIT

identity_available() {
  security find-identity -p codesigning 2>/dev/null | grep -q "$IDENTITY_SHA1"
}

import_private_key() {
  local key_path="$1"
  if [[ ! -f "$key_path" ]]; then
    echo "error: develop signing key not found at $key_path" >&2
    exit 1
  fi
  case "$key_path" in
    "$ROOT"/*)
      echo "error: refuse to read a develop signing private key from inside the repository" >&2
      exit 1
      ;;
  esac

  TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/exilelens-develop-sign.XXXXXX")"
  local keychain="$TEMP_DIR/develop.keychain-db"
  local password
  password="$(openssl rand -hex 16)"
  ORIGINAL_KEYCHAINS="$(security list-keychains -d user | sed 's/"//g')"

  security create-keychain -p "$password" "$keychain"
  security set-keychain-settings -lut 21600 "$keychain"
  security unlock-keychain -p "$password" "$keychain"
  # shellcheck disable=SC2086
  security list-keychains -d user -s "$keychain" $ORIGINAL_KEYCHAINS
  security import "$CERT" -k "$keychain" -T /usr/bin/codesign >/dev/null
  security import "$key_path" -k "$keychain" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
  KEYCHAIN_ARGS=(--keychain "$keychain")
}

if ! identity_available; then
  if [[ -n "${EXILELENS_DEVELOP_SIGNING_KEY:-}" ]]; then
    import_private_key "$EXILELENS_DEVELOP_SIGNING_KEY"
  fi
fi

if ! identity_available; then
  if [[ "${EXILELENS_REQUIRE_DEVELOP_SIGNING:-}" == "1" ]]; then
    echo "error: develop certificate identity is not available, and ad-hoc signing was refused" >&2
    exit 1
  fi
  echo "warning: develop certificate identity is not available; signing ad-hoc instead" >&2
  echo "warning: an ad-hoc develop build does not keep Accessibility permission across updates" >&2
  codesign --force --deep --sign - --timestamp=none "$APP"
  exit 0
fi

FW="$APP/Contents/Frameworks/Sparkle.framework"
if [[ ! -d "$FW" ]]; then
  echo "error: Sparkle.framework is missing from $APP" >&2
  exit 1
fi

sign_item() {
  codesign --force --sign "$IDENTITY_SHA1" --timestamp=none "${KEYCHAIN_ARGS[@]}" "$1"
}

# Sign nested Sparkle code before the framework and the app.
sign_item "$FW/Versions/B/XPCServices/Downloader.xpc"
sign_item "$FW/Versions/B/XPCServices/Installer.xpc"
sign_item "$FW/Versions/B/Updater.app"
sign_item "$FW/Versions/B/Autoupdate"
sign_item "$FW"

REQ_FILE="$(mktemp "${TMPDIR:-/tmp}/exilelens-develop-req.XXXXXX")"
printf '%s\n' "$REQUIREMENT" > "$REQ_FILE"
codesign --force --sign "$IDENTITY_SHA1" --timestamp=none "${KEYCHAIN_ARGS[@]}" -r "$REQ_FILE" "$APP"
rm -f "$REQ_FILE"

codesign --verify --deep --strict "$APP"

designated="$(codesign -d -r- "$APP" 2>/dev/null | awk '/^designated =>/ {print; exit}')"
if [[ "$designated" != "$REQUIREMENT" ]]; then
  echo "error: designated requirement is not the develop certificate requirement" >&2
  echo "$designated" >&2
  exit 1
fi

leaf_dir="$(mktemp -d "${TMPDIR:-/tmp}/exilelens-develop-leaf.XXXXXX")"
codesign -d --extract-certificates="$leaf_dir/cert" "$APP" >/dev/null
leaf_fp="$(openssl x509 -inform DER -in "$leaf_dir/cert0" -noout -fingerprint -sha256 | awk -F= '{print $2}' | tr -d ':')"
rm -rf "$leaf_dir"
if [[ "$leaf_fp" != "$CERT_SHA256" ]]; then
  echo "error: signed app certificate fingerprint does not match ExileLens Develop Signing" >&2
  exit 1
fi

authority="$(codesign -dv --verbose=2 "$APP" 2>&1 | awk -F= '/^Authority=/ {print $2; exit}')"
if [[ "$authority" != "$IDENTITY_NAME" ]]; then
  echo "error: signed app authority is ${authority:-missing}, expected $IDENTITY_NAME" >&2
  exit 1
fi

for nested in \
  "$FW" \
  "$FW/Versions/B/Autoupdate" \
  "$FW/Versions/B/Updater.app" \
  "$FW/Versions/B/XPCServices/Downloader.xpc" \
  "$FW/Versions/B/XPCServices/Installer.xpc"
do
  nested_authority="$(codesign -dv --verbose=2 "$nested" 2>&1 | awk -F= '/^Authority=/ {print $2; exit}')"
  if [[ "$nested_authority" != "$IDENTITY_NAME" ]]; then
    echo "error: $nested is not signed with $IDENTITY_NAME" >&2
    exit 1
  fi
done

echo "Signed app with $IDENTITY_NAME"
echo "$designated"
