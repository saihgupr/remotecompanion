#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/rc-documents-paths.XXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -DRC_DOCUMENTS_PATHS_TESTING \
    -I"$ROOT/RemoteCompanion" \
    "$ROOT/RemoteCompanion/RCDocumentsPaths.m" \
    "$ROOT/tools/test_documents_paths.m" \
    -framework Foundation \
    -o "$BUILD_DIR/test_documents_paths"

"$BUILD_DIR/test_documents_paths"
