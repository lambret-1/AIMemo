#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

SCHEME="AIMemo"
PROJECT="AIMemo.xcodeproj"
DERIVED_DIR="${RUNNER_TEMP:-$ROOT_DIR/build}/AIMemoDeviceDerivedData"
LOG_FILE="${RUNNER_TEMP:-$ROOT_DIR/build}/aimemo-device-build.log"
APP_PATH="$DERIVED_DIR/Build/Products/Release-iphoneos/AIMemo.app"
OUTPUT_IPA="$ROOT_DIR/App-unsigned.ipa"

mkdir -p "$(dirname "$LOG_FILE")" "$DERIVED_DIR"

if ! xcodebuild build \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED_DIR" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  > "$LOG_FILE" 2>&1; then
  tail -n 300 "$LOG_FILE"
  echo "Release device build failed." >&2
  exit 1
fi

if [[ ! -d "$APP_PATH" ]]; then
  echo "Built application not found at $APP_PATH" >&2
  tail -n 120 "$LOG_FILE" >&2
  exit 1
fi

STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/aimemo-ipa.XXXXXX")"
trap 'rm -rf "$STAGING_DIR"' EXIT
mkdir -p "$STAGING_DIR/Payload"
cp -R "$APP_PATH" "$STAGING_DIR/Payload/AIMemo.app"
rm -f "$OUTPUT_IPA"
(
  cd "$STAGING_DIR"
  /usr/bin/zip -qry "$OUTPUT_IPA" Payload
)

if [[ ! -s "$OUTPUT_IPA" ]]; then
  echo "IPA output is missing or empty." >&2
  exit 1
fi

echo "Unsigned IPA created: $OUTPUT_IPA"
ls -lh "$OUTPUT_IPA"