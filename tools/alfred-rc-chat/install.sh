#!/bin/bash
# Install or update RC Assistant in Alfred's workflow folder.
# Usage: ./install.sh [target-workflow-folder]

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
PREFS="${ALFRED_PREFS:-$HOME/Library/Application Support/Alfred/Alfred.alfredpreferences}"
WORKFLOWS="$PREFS/workflows"
BUNDLE="com.saihgupr.rcchat"
TARGET="${1:-}"

if [ -z "$TARGET" ]; then
    for info in "$WORKFLOWS"/*/info.plist; do
        [ -f "$info" ] || continue
        id="$(/usr/libexec/PlistBuddy -c 'Print :bundleid' "$info" 2>/dev/null || true)"
        if [ "$id" = "$BUNDLE" ]; then
            TARGET="$(dirname "$info")"
            break
        fi
    done
fi

if [ -z "$TARGET" ]; then
    TARGET="$WORKFLOWS/user.workflow.A5EB6D74-EFA1-4A44-983F-B9DFD1373ED7"
fi

if [ ! -d "$WORKFLOWS" ]; then
    echo "Alfred workflows folder not found: $WORKFLOWS" >&2
    exit 1
fi

mkdir -p "$TARGET"
rm -rf "$TARGET/rcchat.alfredui"
cp -p "$HERE/info.plist" "$TARGET/info.plist"
cp -p "$HERE/icon.png" "$TARGET/icon.png"
cp -Rp "$HERE/rcchat.alfredui" "$TARGET/rcchat.alfredui"
find "$TARGET/rcchat.alfredui" -name '__pycache__' -type d -prune -exec rm -rf {} +
chmod +x "$TARGET/rcchat.alfredui/scripts/chat.py"

echo "Installed RC Assistant into $TARGET"

# Ask a running Alfred to pick up the new workflow. Best effort only.
if command -v osascript >/dev/null 2>&1; then
    osascript -e "tell application id \"com.runningwithcrayons.Alfred\" to reload workflow \"$BUNDLE\"" >/dev/null 2>&1 || true
fi
