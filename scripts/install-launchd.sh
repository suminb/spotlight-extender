#!/bin/bash
set -e

# Install a launchd job to sync documents periodically

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
PLIST_PATH="$HOME/Library/LaunchAgents/com.spotlightextender.sync.plist"

# Build the CLI tool in release mode
echo "🔨 Building spotlight-sync..."
cd "$PROJECT_DIR"
swift build -c release --product spotlight-sync

# Get the path to the built executable
CLI_PATH="$PROJECT_DIR/.build/release/spotlight-sync"

echo "📝 Creating launchd job..."

cat > "$PLIST_PATH" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.spotlightextender.sync</string>
    <key>ProgramArguments</key>
    <array>
        <string>${CLI_PATH}</string>
        <string>sync</string>
        <string>--files</string>
    </array>
    <key>StartInterval</key>
    <integer>300</integer>
    <key>RunAtLoad</key>
    <true/>
    <key>StandardOutPath</key>
    <string>${HOME}/Library/Logs/SpotlightExtender.log</string>
    <key>StandardErrorPath</key>
    <string>${HOME}/Library/Logs/SpotlightExtender.log</string>
</dict>
</plist>
EOF

echo "🚀 Loading launchd job..."
launchctl unload "$PLIST_PATH" 2>/dev/null || true
launchctl load "$PLIST_PATH"

echo ""
echo "✅ Installed successfully!"
echo ""
echo "The sync will now run:"
echo "  - Immediately on login"
echo "  - Every 5 minutes"
echo ""
echo "Logs: ~/Library/Logs/SpotlightExtender.log"
echo "Indexed files: ~/Library/Application Support/SpotlightExtender/IndexedDocuments/"
echo ""
echo "To uninstall:"
echo "  launchctl unload ~/Library/LaunchAgents/com.spotlightextender.sync.plist"
echo "  rm ~/Library/LaunchAgents/com.spotlightextender.sync.plist"

