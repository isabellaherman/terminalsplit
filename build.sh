#!/bin/zsh
# Compila e instala "Terminal Layouts.app" em ~/Applications
set -e
cd "$(dirname "$0")"
APP="$HOME/Applications/Terminal Layouts.app"
mkdir -p "$APP/Contents/MacOS"
swiftc -O main.swift -o "$APP/Contents/MacOS/TerminalLayouts"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Terminal Layouts</string>
  <key>CFBundleIdentifier</key><string>local.terminal-layouts</string>
  <key>CFBundleExecutable</key><string>TerminalLayouts</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Para organizar as janelas do iTerm2 e do Terminal.</string>
</dict>
</plist>
EOF
codesign --force -s - "$APP"
echo "Instalado em: $APP"
