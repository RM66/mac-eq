#!/bin/sh
set -eu

cd "$(dirname "$0")/../Packages/MacEQCore"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
exec swift test
