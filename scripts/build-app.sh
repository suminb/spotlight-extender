#!/bin/bash
set -e

# Build script for SpotlightExtenderApp
# Creates a proper .app bundle without Xcode IDE

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BUILD_DIR="$PROJECT_DIR/.build-app"
APP_NAME="SpotlightExtender"
BUNDLE_ID="com.spotlightextender.app"

echo "🔨 Building SpotlightExtender.app..."

# Clean and create build directory
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

# Create .app bundle structure
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

# Create Info.plist
cat > "$APP_BUNDLE/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>SpotlightExtender</string>
    <key>CFBundleExecutable</key>
    <string>SpotlightExtender</string>
    <key>CFBundleIdentifier</key>
    <string>com.spotlightextender.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>SpotlightExtender</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2024. All rights reserved.</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>CoreSpotlightContinuation</key>
    <true/>
</dict>
</plist>
EOF

# Create PkgInfo
echo -n "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

echo "📦 Building with SwiftPM..."
cd "$PROJECT_DIR"

# Build release version
swift build -c release --product SpotlightExtender 2>&1

# Get all source files for the library
LIBRARY_SOURCES=$(find "$PROJECT_DIR/Sources/SpotlightExtender" -name "*.swift" | tr '\n' ' ')

echo "🔧 Compiling app bundle..."

# Compile everything together
swiftc \
    -O \
    -target arm64-apple-macosx13.0 \
    -sdk "$(xcrun --show-sdk-path)" \
    -parse-as-library \
    -module-name SpotlightExtenderApp \
    -framework SwiftUI \
    -framework AppKit \
    -framework CoreSpotlight \
    -I "$PROJECT_DIR/.build/release/Modules" \
    $LIBRARY_SOURCES \
    "$PROJECT_DIR/SpotlightExtenderApp/Sources/main.swift" \
    -o "$APP_BUNDLE/Contents/MacOS/SpotlightExtender" \
    2>&1

echo "✅ Built successfully!"
echo ""
echo "📍 App location: $APP_BUNDLE"
echo ""
echo "To install:"
echo "  cp -r \"$APP_BUNDLE\" /Applications/"
echo ""
echo "To run:"
echo "  open \"$APP_BUNDLE\""
