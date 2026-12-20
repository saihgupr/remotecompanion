#!/bin/bash
# Run offline unit & smoke tests for RC Assistant (no phone or GUI required).

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$HERE/build"
TEST_BIN="$BUILD_DIR/RCAssistantTests"
ARCH="$(uname -m)"
DEPLOY_TARGET="14.0"
SDK_PATH="$(xcrun --show-sdk-path --sdk macosx)"

mkdir -p "$BUILD_DIR"

CORE_SOURCES=()
while IFS= read -r file; do
    CORE_SOURCES+=("$file")
done < <(find "$HERE/Sources/Core" -name '*.swift' | sort)

/usr/bin/swiftc \
    -swift-version 5 \
    -warnings-as-errors \
    -target "${ARCH}-apple-macosx${DEPLOY_TARGET}" \
    -sdk "$SDK_PATH" \
    -framework Foundation \
    -o "$TEST_BIN" \
    "${CORE_SOURCES[@]}" \
    "$HERE/Tests/RCAssistantTests.swift"

"$TEST_BIN"

echo "--- CLI wrapper URL encoding checks ---"
chmod +x "$HERE/cli/rc-assistant"
"$TEST_BIN" --verify-cli "$HERE/cli/rc-assistant"

if [ -d "$BUILD_DIR/RC Assistant.app" ]; then
    echo "--- Bundle integrity checks ---"
    plutil -lint "$BUILD_DIR/RC Assistant.app/Contents/Info.plist"
    test -f "$BUILD_DIR/RC Assistant.app/Contents/Resources/AppIcon.icns"
    test -f "$BUILD_DIR/RC Assistant.app/Contents/Resources/rc-mark.png"
    test -x "$BUILD_DIR/RC Assistant.app/Contents/MacOS/RCAssistant"
    LSUI="$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$BUILD_DIR/RC Assistant.app/Contents/Info.plist")"
    if [ "$LSUI" != "false" ]; then
        echo "error: expected LSUIElement=false, got '$LSUI'" >&2
        exit 1
    fi
    SCHEME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleURLTypes:0:CFBundleURLSchemes:0' "$BUILD_DIR/RC Assistant.app/Contents/Info.plist")"
    if [ "$SCHEME" != "rcassistant" ]; then
        echo "error: expected URL scheme 'rcassistant', got '$SCHEME'" >&2
        exit 1
    fi
    codesign --verify --deep --strict "$BUILD_DIR/RC Assistant.app"
    echo "PASS: Bundle integrity checks"
fi
