#!/bin/bash
# Removes Claude Limits and puts your previous status line back.
set -euo pipefail
cd "$(dirname "$0")"
/usr/bin/python3 settings.py remove
launchctl bootout "gui/$(id -u)/local.claude-limits" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/local.claude-limits.plist"
rm -rf "$HOME/Applications/ClaudeLimits.app" "$HOME/Library/Application Support/ClaudeLimits"
echo "Claude Limits is removed."
