#!/bin/bash
# Builds ClaudeLimits.app into ~/Applications.
set -e
cd "$(dirname "$0")"
A="${1:-$HOME/Applications/ClaudeLimits.app}"
mkdir -p "$A/Contents/MacOS"
swiftc -O main.swift -o "$A/Contents/MacOS/ClaudeLimits"
cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.claude-limits</string>
<key>CFBundleName</key><string>Claude Limits</string>
<key>CFBundleExecutable</key><string>ClaudeLimits</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - "$A"
