#!/bin/bash
# Builds Claude Limits, connects it to Claude Code and starts it at login. Safe to run again to update.
set -euo pipefail
cd "$(dirname "$0")"

[[ "$(uname)" == Darwin ]] || { echo "Claude Limits only runs on macOS."; exit 1; }
if ! xcode-select -p >/dev/null 2>&1; then
    echo "Apple's command line tools are needed to build the app. Run this, then try again:"
    echo "  xcode-select --install"
    exit 1
fi

APP="$HOME/Applications/ClaudeLimits.app"
BIN="$APP/Contents/MacOS/ClaudeLimits"
AGENT="$HOME/Library/LaunchAgents/local.claude-limits.plist"

/usr/bin/python3 settings.py check
echo "Building..."
./build.sh "$APP"
/usr/bin/python3 settings.py add "$BIN"

mkdir -p "$(dirname "$AGENT")"
/usr/bin/python3 - "$AGENT" "$BIN" <<'P'
import plistlib, sys
with open(sys.argv[1], "wb") as f:
    plistlib.dump({"Label": "local.claude-limits", "ProgramArguments": [sys.argv[2]],
                   "RunAtLoad": True, "LimitLoadToSessionType": "Aqua"}, f)
P
# bootout returns before the old copy is gone, so starting the new one can need a few tries
launchctl bootout "gui/$(id -u)/local.claude-limits" 2>/dev/null || true
started=
for _ in 1 2 3 4 5; do
    if launchctl bootstrap "gui/$(id -u)" "$AGENT" 2>/dev/null; then started=1; break; fi
    sleep 1
done
[[ -n "$started" ]] || { echo "Installed, but it could not start. Log out and back in, or open $APP"; exit 1; }

echo "Done. Look for Session and Week in your menu bar."
echo "The numbers appear after Claude's next reply in Claude Code."
