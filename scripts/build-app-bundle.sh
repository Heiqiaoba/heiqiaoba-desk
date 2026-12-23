#!/bin/bash
# Assemble a minimal macOS .app around the SwiftPM executable so it has a bundle
# identifier and runs as a menu-bar accessory (LSUIElement). No full Xcode needed.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-debug}"
CLANG_MODULE_CACHE_PATH="$ROOT/.build/clang-cache" swift build --disable-sandbox -c "$CONFIG"
BIN_PATH="$(CLANG_MODULE_CACHE_PATH="$ROOT/.build/clang-cache" swift build --disable-sandbox -c "$CONFIG" --show-bin-path)/HeiQiaoBaDesk"

APP_DIR="$ROOT/.build/HeiQiaoBa Desk.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/HeiQiaoBaDesk"

cat > "$APP_DIR/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh-Hans</string>
    <key>CFBundleExecutable</key>
    <string>HeiQiaoBaDesk</string>
    <key>CFBundleIdentifier</key>
    <string>com.heiqiaoba.desk</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>HeiQiaoBa Desk</string>
    <key>CFBundleDisplayName</key>
    <string>HeiQiaoBa Desk</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

# Ad-hoc local signature; no developer identity or network needed.
codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true

echo "Built $APP_DIR"
