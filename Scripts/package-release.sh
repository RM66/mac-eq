#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

xcodebuild \
  -project MacEQ.xcodeproj \
  -scheme MacEQ \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  build

BUILD_SETTINGS=$(xcodebuild \
  -project MacEQ.xcodeproj \
  -scheme MacEQ \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -showBuildSettings)
TARGET_BUILD_DIR=$(printf '%s\n' "$BUILD_SETTINGS" | awk -F' = ' '/^[[:space:]]*TARGET_BUILD_DIR = / { print $2; exit }')
APP_PATH="$TARGET_BUILD_DIR/MacEQ.app"

if [ ! -d "$APP_PATH" ]; then
  echo "Release app not found at $APP_PATH" >&2
  exit 1
fi

mkdir -p dist
ZIP_PATH="dist/MacEQ-macOS.zip"
rm -f "$ZIP_PATH"
ditto -c -k --norsrc --keepParent "$APP_PATH" "$ZIP_PATH"
echo "Created $ZIP_PATH"
