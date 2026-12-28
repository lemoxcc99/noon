#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

CONFIGURATION="debug"
APP_NAME="Noon Dev"
BUNDLE_IDENTIFIER="app.noon.dev"
VERSION="${NOON_VERSION:-0.1.0}"
BUILD_NUMBER="${NOON_BUILD_NUMBER:-1}"
if [[ ! "$VERSION" =~ ^[0-9]+[.][0-9]+[.][0-9]+$ || ! "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]]; then
    echo "Expected NOON_VERSION=x.y.z and a positive integer NOON_BUILD_NUMBER" >&2
    exit 1
fi

for argument in "$@"; do
    case "$argument" in
        --release)
            CONFIGURATION="release"
            APP_NAME="Noon"
            BUNDLE_IDENTIFIER="app.noon"
            ;;
        *)
            printf 'Usage: %s [--release]\n' "$0" >&2
            exit 1
            ;;
    esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "$REPO_ROOT"
swift build -c "$CONFIGURATION"
BIN_PATH="$(swift build -c "$CONFIGURATION" --show-bin-path)"
EXECUTABLE_SOURCE="${BIN_PATH}/NoonApp"

if [[ ! -x "$EXECUTABLE_SOURCE" ]]; then
    printf 'Missing built executable at %s\n' "$EXECUTABLE_SOURCE" >&2
    exit 1
fi

APP_BUNDLE="${REPO_ROOT}/build/${APP_NAME}.app"
rm -rf "$APP_BUNDLE"
mkdir -p "${APP_BUNDLE}/Contents/MacOS" "${APP_BUNDLE}/Contents/Resources/MenuBar"

cp "$EXECUTABLE_SOURCE" "${APP_BUNDLE}/Contents/MacOS/NoonApp"
chmod +x "${APP_BUNDLE}/Contents/MacOS/NoonApp"
printf 'APPL????' > "${APP_BUNDLE}/Contents/PkgInfo"

cat > "${APP_BUNDLE}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>zh-Hans</string>
    </array>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>NoonApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_IDENTIFIER}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticTermination</key>
    <false/>
    <key>NSSupportsSuddenTermination</key>
    <false/>
</dict>
</plist>
EOF

for scale in 1 2 3; do
    cp "Sources/NoonApp/Resources/MenuBar/noon-menubar@${scale}x.png" "${APP_BUNDLE}/Contents/Resources/MenuBar/"
done

RESOURCE_BUNDLE="${BIN_PATH}/Noon_NoonApp.bundle"
if [[ ! -d "$RESOURCE_BUNDLE" ]]; then
    printf 'Missing Noon resources at %s\n' "$RESOURCE_BUNDLE" >&2
    exit 1
fi
cp -R "$RESOURCE_BUNDLE" "${APP_BUNDLE}/Contents/Resources/"
cp LICENSE "${APP_BUNDLE}/Contents/Resources/LICENSE.txt"

SOURCE_ICON="${REPO_ROOT}/assets/brand/noon/noon.png"
ICON_TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/noon-iconset.XXXXXX")"
trap 'rm -rf "$ICON_TMP_DIR"' EXIT
ICONSET_DIR="${ICON_TMP_DIR}/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"

sips -s format png -z 16 16 "$SOURCE_ICON" --out "${ICONSET_DIR}/icon_16x16.png" >/dev/null
sips -s format png -z 32 32 "$SOURCE_ICON" --out "${ICONSET_DIR}/icon_16x16@2x.png" >/dev/null
sips -s format png -z 32 32 "$SOURCE_ICON" --out "${ICONSET_DIR}/icon_32x32.png" >/dev/null
sips -s format png -z 64 64 "$SOURCE_ICON" --out "${ICONSET_DIR}/icon_32x32@2x.png" >/dev/null
sips -s format png -z 128 128 "$SOURCE_ICON" --out "${ICONSET_DIR}/icon_128x128.png" >/dev/null
sips -s format png -z 256 256 "$SOURCE_ICON" --out "${ICONSET_DIR}/icon_128x128@2x.png" >/dev/null
sips -s format png -z 256 256 "$SOURCE_ICON" --out "${ICONSET_DIR}/icon_256x256.png" >/dev/null
sips -s format png -z 512 512 "$SOURCE_ICON" --out "${ICONSET_DIR}/icon_256x256@2x.png" >/dev/null
sips -s format png -z 512 512 "$SOURCE_ICON" --out "${ICONSET_DIR}/icon_512x512.png" >/dev/null
sips -s format png -z 1024 1024 "$SOURCE_ICON" --out "${ICONSET_DIR}/icon_512x512@2x.png" >/dev/null

if ! iconutil -c icns "$ICONSET_DIR" -o "${APP_BUNDLE}/Contents/Resources/AppIcon.icns" 2>/dev/null; then
    sips -z 512 512 -s format icns "$SOURCE_ICON" --out "${APP_BUNDLE}/Contents/Resources/AppIcon.icns" >/dev/null
fi

xattr -cr "$APP_BUNDLE" || true

SIGN_IDENTITY="${NOON_SIGN_IDENTITY:--}"
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    codesign --force --deep --sign - "$APP_BUNDLE"
else
    codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
fi

plutil -lint "${APP_BUNDLE}/Contents/Info.plist" >/dev/null
codesign --verify --deep --strict "$APP_BUNDLE"

printf '%s\n' "$APP_BUNDLE"
