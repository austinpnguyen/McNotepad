#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "1/3 Building Rust core static library (mcnotepad-ffi)..."
cargo build --release -p mcnotepad-ffi

echo "2/3 Generating & building native Apple macOS app (SwiftUI + AppKit + Rust FFI)..."
cd "$ROOT_DIR/macos"
xcodegen generate
xcodebuild \
    -project McNotepadMac.xcodeproj \
    -scheme McNotepad \
    -configuration Release \
    -derivedDataPath "$ROOT_DIR/macos/DerivedData" \
    build | tail -n 15

echo "3/3 Packaging dist/McNotepad.app..."
APP_DIR="$ROOT_DIR/dist/McNotepad.app"
rm -rf "$APP_DIR"
mkdir -p "$ROOT_DIR/dist"
cp -R "$ROOT_DIR/macos/DerivedData/Build/Products/Release/McNotepad.app" "$APP_DIR"

# Generate crisp .icns from the shared 1024x1024 app icon
ICON_PNG="$ROOT_DIR/ios/McNotepad/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
if [[ -f "$ICON_PNG" ]] && command -v iconutil >/dev/null 2>&1; then
    ICONSET="$ROOT_DIR/dist/McNotepad.iconset"
    rm -rf "$ICONSET"
    mkdir -p "$ICONSET"
    for sz in 16 32 128 256 512; do
        sips -z "$sz" "$sz" "$ICON_PNG" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
        sz2=$((sz * 2))
        sips -z "$sz2" "$sz2" "$ICON_PNG" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
    rm -rf "$ICONSET"
fi

codesign --force --deep --sign - "$APP_DIR" 2>/dev/null || true

echo "Bundled native macOS app at: $APP_DIR"
