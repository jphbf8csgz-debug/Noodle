#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="h_da Moodle"
FINAL_BUNDLE="${ROOT_DIR}/${APP_NAME}.app"
STAGE_ROOT="/tmp/hda-moodle-build-stage"
STAGE_BUNDLE="${STAGE_ROOT}/${APP_NAME}.app"
CONTENTS_DIR="${STAGE_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
MODULE_CACHE="/tmp/hda-moodle-module-cache"
# Muss zu LSMinimumSystemVersion in Resources/Info.plist passen.
MIN_MACOS="13.0"

mkdir -p "${MODULE_CACHE}"
export CLANG_MODULE_CACHE_PATH="${MODULE_CACHE}"
export SWIFT_MODULE_CACHE_PATH="${MODULE_CACHE}"

echo "==> Baue ${APP_NAME}.app ..."

rm -rf "${STAGE_ROOT}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

echo "==> Erzeuge App-Icon ..."
swift -module-cache-path "${MODULE_CACHE}" "${ROOT_DIR}/Scripts/generate_icon.swift" "${ROOT_DIR}/Resources/AppIconSource.png" "${RESOURCES_DIR}/AppIcon.icns"

echo "==> Kopiere Ressourcen ..."
cp "${ROOT_DIR}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
cp "${ROOT_DIR}/Resources/moodle-clean.css" "${RESOURCES_DIR}/moodle-clean.css"
cp "${ROOT_DIR}/Resources/moodle-inject.js" "${RESOURCES_DIR}/moodle-inject.js"

echo "==> Kompiliere Swift-Quellen (Universal: Apple Silicon + Intel, ab macOS ${MIN_MACOS}) ..."
SOURCES=(
    "${ROOT_DIR}/Sources/Preferences.swift"
    "${ROOT_DIR}/Sources/KeychainStore.swift"
    "${ROOT_DIR}/Sources/LoginSheetController.swift"
    "${ROOT_DIR}/Sources/SettingsWindowController.swift"
    "${ROOT_DIR}/Sources/QuickSwitcherController.swift"
    "${ROOT_DIR}/Sources/DownloadManager.swift"
    "${ROOT_DIR}/Sources/VPNManager.swift"
    "${ROOT_DIR}/Sources/WebViewManager.swift"
    "${ROOT_DIR}/Sources/MainWindowController.swift"
    "${ROOT_DIR}/Sources/main.swift"
)
ARCH_BINARIES=()
for ARCH in arm64 x86_64; do
    echo "    -> ${ARCH}"
    swiftc \
        -O \
        -target "${ARCH}-apple-macosx${MIN_MACOS}" \
        -module-cache-path "${MODULE_CACHE}" \
        -framework AppKit \
        -framework WebKit \
        -framework Security \
        "${SOURCES[@]}" \
        -o "${STAGE_ROOT}/hdaMoodle-${ARCH}"
    ARCH_BINARIES+=("${STAGE_ROOT}/hdaMoodle-${ARCH}")
done
lipo -create "${ARCH_BINARIES[@]}" -output "${MACOS_DIR}/hdaMoodle"
rm -f "${ARCH_BINARIES[@]}"

echo "==> Signiere App-Bundle (Ad-hoc) ..."
xattr -cr "${STAGE_BUNDLE}"
codesign --force --deep --sign - "${STAGE_BUNDLE}"
codesign --verify --deep --strict "${STAGE_BUNDLE}"

echo "==> Kopiere signiertes App-Bundle ins Projektverzeichnis ..."
rm -rf "${FINAL_BUNDLE}"
cp -R "${STAGE_BUNDLE}" "${FINAL_BUNDLE}"
rm -rf "${STAGE_ROOT}"

echo "==> Fertig! App liegt unter:"
echo "    ${FINAL_BUNDLE}"
