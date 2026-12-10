#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
IOS_DIR="$ROOT_DIR/ios"
cd "$IOS_DIR"

if [[ ! -f "LocalSigning.xcconfig" ]]; then
    echo "Missing ios/LocalSigning.xcconfig."
    echo "Copy ios/LocalSigning.xcconfig.example to ios/LocalSigning.xcconfig and set DEVELOPMENT_TEAM."
    exit 1
fi

echo "Generating Xcode project with XcodeGen..."
xcodegen generate

DEVICE_ID="${1:-}"
if [[ -z "$DEVICE_ID" ]]; then
    DEVICE_ID="$(xcrun devicectl list devices | awk '/available/ && /iPhone/ {print $3; exit}')"
fi

if [[ -z "$DEVICE_ID" ]]; then
    echo "No available physical iPhone found. Connect an iPhone or pass its device ID as an argument."
    exit 1
fi

echo "Building McNotepad for iOS device ($DEVICE_ID)..."
xcodebuild \
    -project McNotepad.xcodeproj \
    -scheme McNotepad \
    -configuration Debug \
    -destination "id=$DEVICE_ID" \
    -derivedDataPath "$IOS_DIR/DerivedData" \
    -allowProvisioningUpdates \
    build

APP_PATH="$IOS_DIR/DerivedData/Build/Products/Debug-iphoneos/McNotepad.app"
BUNDLE_ID="$(awk -F'=' '/^PRODUCT_BUNDLE_IDENTIFIER/ {gsub(/[[:space:]]/, "", $2); print $2}' LocalSigning.xcconfig)"
BUNDLE_ID="${BUNDLE_ID:-com.mcnotepad.ios}"

echo "Installing $APP_PATH onto device $DEVICE_ID..."
xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH"

echo "Launching $BUNDLE_ID..."
xcrun devicectl device process launch --device "$DEVICE_ID" "$BUNDLE_ID"
