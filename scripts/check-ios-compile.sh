#!/usr/bin/env bash
# Compiles the package for iOS and type-checks the app's SwiftUI files against the iOS SDK in Swift 6 mode.
# It needs only Xcode's iOS SDK, not the iOS platform download or a simulator, so it works on a fresh Mac. The full
# build (xcodegen + xcodebuild) is what CI runs and what Xcode does when you press Run.
set -euo pipefail
cd "$(dirname "$0")/.."

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
SCRATCH="${TMPDIR:-/tmp}/folio-pro-ios-build"
TARGET="arm64-apple-ios18.0"

swift build --sdk "$SDK" --triple "$TARGET" --scratch-path "$SCRATCH" > /dev/null
# Xcode 27 puts the module in the products folder itself, older versions in its Modules folder.
BIN="$(swift build --sdk "$SDK" --triple "$TARGET" --scratch-path "$SCRATCH" --show-bin-path)"
# shellcheck disable=SC2046
xcrun swiftc -typecheck -parse-as-library -swift-version 6 -sdk "$SDK" -target "$TARGET" -I "$BIN" -I "$BIN/Modules" \
  $(find App -name '*.swift')
# The widget is a program of its own (its own @main), with the app's colors.
# shellcheck disable=SC2046
xcrun swiftc -typecheck -parse-as-library -swift-version 6 -sdk "$SDK" -target "$TARGET" -I "$BIN" -I "$BIN/Modules" \
  App/Theme.swift $(find Widget -name '*.swift')
echo "ios compile check: ok"
