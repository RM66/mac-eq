#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
CONFIGURATION="${CONFIGURATION:-Debug}"

exec xcodebuild \
  -project MacEQ.xcodeproj \
  -scheme MacEQ \
  -configuration "$CONFIGURATION" \
  -destination 'platform=macOS' \
  build
