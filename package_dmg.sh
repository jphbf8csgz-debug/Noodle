#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
chmod +x "${ROOT_DIR}/package_dmg.sh" 2>/dev/null || true

APP_NAME="Noodle"
SOURCE_APP="${ROOT_DIR}/${APP_NAME}.app"
SOURCE_PDF="${ROOT_DIR}/Anleitung - Noodle.pdf"
FINAL_DMG="${ROOT_DIR}/${APP_NAME}.dmg"

STAGE_DIR="/tmp/noodle-dmg-stage"
DMG_ROOT="${STAGE_DIR}/root"
BG_DIR="${DMG_ROOT}/.background"
RW_DMG="${STAGE_DIR}/${APP_NAME}-rw.dmg"
STAGE_DMG="${STAGE_DIR}/${APP_NAME}.dmg"
MODULE_CACHE="/tmp/hda-moodle-module-cache"

mkdir -p "${MODULE_CACHE}"

if [[ ! -d "${SOURCE_APP}" ]]; then
    echo "App-Bundle nicht gefunden — baue zuerst mit ./build.sh ..."
    "${ROOT_DIR}/build.sh"
fi

# Falls das Volume vom vorherigen Öffnen noch gemountet ist, sauber auswerfen
if [[ -d "/Volumes/${APP_NAME}" ]]; then
    echo "==> Werfe bereits geöffnetes Volume '/Volumes/${APP_NAME}' aus ..."
    /usr/bin/hdiutil detach "/Volumes/${APP_NAME}" -force >/dev/null 2>&1 || true
    sleep 1
fi

echo "==> Bereite DMG-Inhalt & Retina-Artwork vor ..."
rm -rf "${STAGE_DIR}"
mkdir -p "${DMG_ROOT}" "${BG_DIR}"

cp -R "${SOURCE_APP}" "${DMG_ROOT}/${APP_NAME}.app"
xattr -cr "${DMG_ROOT}/${APP_NAME}.app"
codesign --force --deep --sign - "${DMG_ROOT}/${APP_NAME}.app"
codesign --verify --deep --strict "${DMG_ROOT}/${APP_NAME}.app"

# Standard macOS Drag-to-Applications Symlink
ln -s /Applications "${DMG_ROOT}/Applications"

# Benutzerhandbuch beilegen
TARGET_PDF="${DMG_ROOT}/Anleitung - Noodle.pdf"
if [[ -f "${SOURCE_PDF}" ]]; then
    cp "${SOURCE_PDF}" "${TARGET_PDF}"
    xattr -cr "${TARGET_PDF}" || true
fi

# Retina-Hintergrundbild (1x + 2x -> HiDPI TIFF) & dunkles PDF-Handbuch-Icon generieren
ICON_SRC="${DMG_ROOT}/${APP_NAME}.app/Contents/Resources/AppIcon.icns"
/usr/bin/swift -module-cache-path "${MODULE_CACHE}" \
    "${ROOT_DIR}/Scripts/generate_dmg_assets.swift" \
    "${ICON_SRC}" \
    "${STAGE_DIR}/bg_1x.png" \
    "${STAGE_DIR}/bg_2x.png" \
    "${TARGET_PDF}"

/usr/bin/tiffutil -cathidpicheck "${STAGE_DIR}/bg_1x.png" "${STAGE_DIR}/bg_2x.png" -out "${BG_DIR}/background.tiff" >/dev/null

# Eigenes Volume-Icon setzen
if [[ -f "${ICON_SRC}" ]]; then
    cp "${ICON_SRC}" "${DMG_ROOT}/.VolumeIcon.icns"
fi

echo "==> Erzeuge beschreibbares Zwischen-Image für Finder-Layout ..."
/usr/bin/hdiutil create \
    -volname "${APP_NAME}" \
    -srcfolder "${DMG_ROOT}" \
    -ov \
    -fs HFS+ \
    -format UDRW \
    "${RW_DMG}" >/dev/null

/usr/bin/hdiutil resize -size 80m "${RW_DMG}" >/dev/null 2>&1 || true

echo "==> Konfiguriere Finder-Fenster, Hintergrund & Icon-Positionen ..."
MOUNT_OUTPUT="$(/usr/bin/hdiutil attach -readwrite -noverify -noautoopen "${RW_DMG}")"
DEV_NAME="$(echo "${MOUNT_OUTPUT}" | /usr/bin/grep -E '^/dev/' | /usr/bin/head -n 1 | /usr/bin/awk '{print $1}')"
MOUNT_DIR="/Volumes/${APP_NAME}"

if [[ -x "/usr/bin/SetFile" && -f "${MOUNT_DIR}/.VolumeIcon.icns" ]]; then
    /usr/bin/SetFile -c icnC "${MOUNT_DIR}/.VolumeIcon.icns" 2>/dev/null || true
    /usr/bin/SetFile -a C "${MOUNT_DIR}" 2>/dev/null || true
fi

# Fensterhoehe passend zum Hintergrund (ohne Handbuch kuerzer)
if [[ -f "${TARGET_PDF}" ]]; then WIN_BOTTOM=648; else WIN_BOTTOM=468; fi

/usr/bin/osascript <<EOF
tell application "Finder"
    tell disk "${APP_NAME}"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 120, 860, ${WIN_BOTTOM}}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 100
        set text size of viewOptions to 12
        set background picture of viewOptions to file ".background:background.tiff"

        set position of item "${APP_NAME}.app" of container window to {185, 178}
        set position of item "Applications" of container window to {475, 178}
        try
            set position of item "Anleitung - Noodle.pdf" of container window to {330, 398}
        end try

        -- Versteckte Systemdateien aus dem Sichtbereich schieben (falls versteckte Dateien im Finder aktiv sind)
        try
            set position of item ".background" of container window to {185, 880}
        end try
        try
            set position of item ".VolumeIcon.icns" of container window to {330, 880}
        end try
        try
            set position of item ".fseventsd" of container window to {475, 880}
        end try

        close
        open
        update without registering applications
        delay 2
        close
    end tell
end tell
EOF

# Schreibrechte zurücknehmen & .DS_Store flushen
chmod -Rf go-w "${MOUNT_DIR}" 2>/dev/null || true
sync
sleep 1

echo "==> Werfe Zwischen-Image aus & komprimiere finales DMG ..."
/usr/bin/hdiutil detach "${DEV_NAME}" -force >/dev/null

/usr/bin/hdiutil convert "${RW_DMG}" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    -o "${STAGE_DMG}" >/dev/null

echo "==> Überprüfe DMG-Integrität ..."
/usr/bin/hdiutil verify "${STAGE_DMG}" >/dev/null

rm -f "${FINAL_DMG}"
cp "${STAGE_DMG}" "${FINAL_DMG}"
rm -rf "${STAGE_DIR}"

echo "==> Fertig! Designtes DMG liegt unter:"
echo "    ${FINAL_DMG}"
