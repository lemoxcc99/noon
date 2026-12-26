#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
if [[ -n "${NOON_PREVIEW_DIR:-}" && "$NOON_PREVIEW_DIR" != /* ]]; then
    export NOON_PREVIEW_DIR="$PWD/$NOON_PREVIEW_DIR"
fi
cd "$(dirname "$0")/.."
swift build --build-tests "$@"
products="$(swift build --show-bin-path "$@")"
temporary="${TMPDIR:-/tmp}"
work="$(mktemp -d "${temporary%/}/noon-panel.XXXXXX")"
trap 'rm -rf "$work"' EXIT

app="$work/NoonPanelCheck.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
ditto "$products/Noon_NoonApp.bundle" "$app/Contents/Resources/Noon_NoonApp.bundle"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
    <key>CFBundleExecutable</key><string>NoonPanelCheck</string>
    <key>CFBundleName</key><string>NoonPanelCheck</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleIdentifier</key><string>app.noon.tests.panel</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>zh-Hans</string></array>
    <key>LSUIElement</key><true/>
</dict></plist>
PLIST

if [[ -d "$products/ExecutableModules" ]]; then
    objects=("$products"/ExecutableModules/NoonApp-*-testable.o "$products/NoonCore.o")
else
    objects=("$products"/NoonApp.build/*.swift.o "$products"/NoonCore.build/*.swift.o)
fi
swiftc -parse-as-library -swift-version 6 -target arm64-apple-macos15.0 \
    -I "$products" -I "$products/Modules" \
    "$PWD/Tests/PanelCheck/PanelCheck.swift" Tests/NoonAppTests/ToolFixture.swift "${objects[@]}" -o "$app/Contents/MacOS/NoonPanelCheck"
codesign --force --deep --sign - "$app"
cd "$work"
case "${NOON_TEST_LANGUAGE:-}" in
    en|zh-Hans) ./NoonPanelCheck.app/Contents/MacOS/NoonPanelCheck -AppleLanguages "($NOON_TEST_LANGUAGE)" ;;
    *) ./NoonPanelCheck.app/Contents/MacOS/NoonPanelCheck ;;
esac
