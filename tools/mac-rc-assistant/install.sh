#!/bin/bash
# Build RC Assistant.app and optionally install it to /Applications and link rc-assistant CLI.
#
# Usage:
#   ./install.sh                          # install to /Applications and /usr/local/bin
#   ./install.sh --dry-run                # build and print install actions without copying
#   ./install.sh --app-dir <dir>          # custom app install directory
#   ./install.sh --bin-dir <dir>          # custom CLI symlink directory
#   ./install.sh --no-cli                 # skip symlinking rc-assistant

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="/Applications"
BIN_DIR="/usr/local/bin"
INSTALL_CLI=1
DRY_RUN=0

while [ "$#" -gt 0 ]; do
    case "$1" in
        --app-dir)
            APP_DIR="$2"
            shift 2
            ;;
        --bin-dir)
            BIN_DIR="$2"
            shift 2
            ;;
        --no-cli)
            INSTALL_CLI=0
            shift
            ;;
        --dry-run)
            DRY_RUN=1
            shift
            ;;
        -h|--help)
            sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 2
            ;;
    esac
done

"$HERE/build.sh"

BUILT_APP="$HERE/build/RC Assistant.app"
DEST_APP="$APP_DIR/RC Assistant.app"
CLI_SRC="$HERE/cli/rc-assistant"
CLI_DEST="$BIN_DIR/rc-assistant"

if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] would install: $BUILT_APP -> $DEST_APP"
    if [ "$INSTALL_CLI" -eq 1 ]; then
        echo "[dry-run] would link:    $CLI_DEST -> $CLI_SRC"
    fi
    exit 0
fi

mkdir -p "$APP_DIR"
rm -rf "$DEST_APP"
ditto "$BUILT_APP" "$DEST_APP"
echo "Installed $DEST_APP"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREGISTER" ]; then
    "$LSREGISTER" -f "$DEST_APP" >/dev/null 2>&1 || true
fi

if [ "$INSTALL_CLI" -eq 1 ]; then
    mkdir -p "$BIN_DIR"
    ln -sfn "$CLI_SRC" "$CLI_DEST"
    echo "Linked $CLI_DEST -> $CLI_SRC"
fi
