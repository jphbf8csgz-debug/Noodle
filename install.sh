#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="h_da Moodle.app"
SOURCE_APP="${ROOT_DIR}/${APP_NAME}"
TARGET_APP="/Applications/${APP_NAME}"

if [[ ! -d "${SOURCE_APP}" ]]; then
    echo "App-Bundle nicht gefunden — baue zuerst mit ./build.sh ..."
    "${ROOT_DIR}/build.sh"
fi

echo "==> Installiere ${APP_NAME} nach /Applications ..."
rm -rf "${TARGET_APP}"
cp -R "${SOURCE_APP}" "${TARGET_APP}"
xattr -cr "${TARGET_APP}"
codesign --force --deep --sign - "${TARGET_APP}" >/dev/null 2>&1 || true
echo "==> Installiert: ${TARGET_APP}"
echo "Du kannst die App jetzt über Spotlight (\"h_da Moodle\") oder den Programme-Ordner starten."
