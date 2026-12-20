#!/bin/bash
# Build standalone native macOS RC Assistant.app with /usr/bin/swiftc.
# Does NOT install to /Applications or /usr/local/bin.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$HERE/../.." && pwd)"
ALFRED_DIR="$REPO_ROOT/tools/alfred-rc-chat"
SRC_ICON="$ALFRED_DIR/icon.png"
SRC_MARK="$ALFRED_DIR/rcchat.alfredui/resources/rc-mark.png"
BUILD_DIR="$HERE/build"
APP_BUNDLE="$BUILD_DIR/RC Assistant.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"
ARCH="$(uname -m)"
DEPLOY_TARGET="14.0"
SDK_PATH="$(xcrun --show-sdk-path --sdk macosx)"

if [ ! -x /usr/bin/swiftc ]; then
    echo "error: /usr/bin/swiftc not found" >&2
    exit 1
fi
if [ ! -f "$SRC_ICON" ]; then
    echo "error: missing icon source at $SRC_ICON" >&2
    exit 1
fi
if [ ! -f "$SRC_MARK" ]; then
    echo "error: missing brand mark source at $SRC_MARK" >&2
    exit 1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

# Generate AppIcon.icns from tools/alfred-rc-chat/icon.png.
TMP_ICONSET="$(mktemp -d "${TMPDIR:-/tmp}/rcassistant-icon.XXXXXX")"
trap 'rm -rf "$TMP_ICONSET"' EXIT
ICONSET="$TMP_ICONSET/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$SRC_ICON" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    if [ "$double" -le 1024 ]; then
        sips -z "$double" "$double" "$SRC_ICON" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
    fi
done
iconutil -c icns "$ICONSET" -o "$RESOURCES_DIR/AppIcon.icns"

# Copy brand mark and Info.plist.
cp -p "$SRC_MARK" "$RESOURCES_DIR/rc-mark.png"
cp -p "$HERE/Info.plist" "$CONTENTS/Info.plist"
plutil -lint "$CONTENTS/Info.plist" >/dev/null

# Collect Swift sources.
CORE_SOURCES=()
while IFS= read -r file; do
    CORE_SOURCES+=("$file")
done < <(find "$HERE/Sources/Core" -name '*.swift' | sort)

APP_SOURCES=()
while IFS= read -r file; do
    APP_SOURCES+=("$file")
done < <(find "$HERE/Sources/App" -name '*.swift' | sort)

/usr/bin/swiftc \
    -O \
    -swift-version 5 \
    -warnings-as-errors \
    -target "${ARCH}-apple-macosx${DEPLOY_TARGET}" \
    -sdk "$SDK_PATH" \
    -framework AppKit \
    -framework Foundation \
    -o "$MACOS_DIR/RCAssistant" \
    "${CORE_SOURCES[@]}" \
    "${APP_SOURCES[@]}"

# Ad-hoc sign so LaunchServices and local execution work cleanly.
codesign --force --sign - --deep "$APP_BUNDLE" >/dev/null 2>&1
codesign --verify --deep --strict "$APP_BUNDLE" >/dev/null 2>&1

chmod +x "$HERE/cli/rc-assistant"

echo "Built $APP_BUNDLE (${ARCH}, min macOS ${DEPLOY_TARGET})"
