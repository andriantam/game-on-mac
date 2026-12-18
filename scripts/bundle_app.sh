#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MacWinShell"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"

echo "1. Building Windows XInput DLLs & diagnostics..."
"$ROOT_DIR/scripts/build_xinput_dlls.sh"

echo "2. Compiling MacWinShell (Swift release)..."
cd "$ROOT_DIR"
mkdir -p "$BUILD_DIR" /tmp/macwinshell-modcache
BIN_PATH="$BUILD_DIR/$APP_NAME"
SDK_PATH="$(xcrun --show-sdk-path)"

SWIFT_FILES=()
while IFS= read -r file; do
    SWIFT_FILES+=("$file")
done < <(find "Sources/MacWinShell" -name "*.swift" | sort)

swiftc -O \
    -target arm64-apple-macosx14.0 \
    -sdk "$SDK_PATH" \
    -module-cache-path /tmp/macwinshell-modcache \
    -parse-as-library \
    -framework SwiftUI \
    -framework AppKit \
    -framework GameController \
    -framework CoreHaptics \
    "${SWIFT_FILES[@]}" \
    -o "$BIN_PATH"

echo "3. Packaging $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp -R "$ROOT_DIR/Resources/win32" "$APP_BUNDLE/Contents/Resources/win32"
cp -R "$ROOT_DIR/Resources/macos" "$APP_BUNDLE/Contents/Resources/macos"

cat > "$APP_BUNDLE/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>MacWinShell</string>
    <key>CFBundleDisplayName</key>
    <string>MacWinShell</string>
    <key>CFBundleIdentifier</key>
    <string>com.macwinshell.app</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleExecutable</key>
    <string>MacWinShell</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>GCSupportsControllerUserInteraction</key>
    <true/>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>MacWinShell uses Bluetooth to read PS4 DualShock 4 controllers and map them live to Xbox 360 controllers.</string>
</dict>
</plist>
EOF

echo "Done! App bundle ready at: $APP_BUNDLE"
