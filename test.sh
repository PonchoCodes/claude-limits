#!/bin/bash
# Tests the numbers and the installer with made-up data in a temporary folder.
set -euo pipefail
cd "$(dirname "$0")"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/my home" CLAUDE_LIMITS_DIR="$T/data"
unset CLAUDE_CONFIG_DIR
mkdir -p "$HOME/.claude" "$T/bin"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/launchctl"; chmod +x "$T/bin/launchctl"  # never touch the real one
export PATH="$T/bin:$PATH"
SET="$HOME/.claude/settings.json"; BIN="$HOME/Applications/ClaudeLimits.app/Contents/MacOS/ClaudeLimits"
now=$(date +%s); R=$((now + 7200)); W=$((now + 300000)); fails=0

check() { if [[ "$2" == "$3" ]]; then echo "ok    $1"; else echo "FAIL  $1: wanted [$3], got [$2]"; fails=1; fi; }
report() { echo "{\"session_id\":\"$1\",\"rate_limits\":{\"five_hour\":{\"used_percentage\":$2,\"resets_at\":$4},\"seven_day\":{\"used_percentage\":$3,\"resets_at\":$W}}}"; }
send() { report "$@" | "$BIN" --statusline | sed $'s/\x1b\\[[0-9]*m//g' | sed -E 's/Session ([0-9]+)%.*Week ([0-9]+)%.*/\1 \2/'; }
get() { /usr/bin/python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('statusLine',{}).get('command','none'))" "$SET"; }

# installer, with an existing status line that has quotes in it
OLD="cat >/dev/null; echo \"it's mine\""
/usr/bin/python3 -c "import json,sys; json.dump({'model':'x','statusLine':{'type':'command','command':sys.argv[2],'padding':2}}, open(sys.argv[1],'w'))" "$SET" "$OLD"
./install.sh >/dev/null 2>&1; ONE="$(get)"
./install.sh >/dev/null 2>&1; check "installing twice changes nothing more" "$(get)" "$ONE"
check "existing status line still shows" "$(report X 11 22 $R | /bin/sh -c "$ONE")" "it's mine"
check "numbers are saved behind it" "$(echo '{}' | "$BIN" --statusline | sed $'s/\x1b\\[[0-9]*m//g' | grep -oE '[0-9]+%' | xargs)" "11% 22%"
rm -rf "$CLAUDE_LIMITS_DIR"

# numbers
check "no data" "$(echo '{}' | "$BIN" --statusline)" "Limits show after the first reply"
check "first report" "$(send A 20 83 $R)" "20 83"
check "idle session's old numbers are ignored" "$(send B 2 43 $R)" "20 83"
check "idle session's old window is ignored" "$(send D 90 43 $((R - 18000)))" "20 83"
check "a new reply updates" "$(send B 21 84 $R)" "21 84"
check "repeating old numbers is ignored" "$(send A 20 83 $R)" "21 84"
check "an early reset lowers it" "$(send A 5 10 $R)" "5 10"
check "a new window starts over" "$(send E 1 10 $((R + 18000)))" "1 10"
rm -rf "$CLAUDE_LIMITS_DIR"
check "an expired window reads 0" "$(send A 97 82 $((now - 5)))" "0 82"

# uninstaller
./uninstall.sh >/dev/null; check "uninstall restores the old status line" "$(get)" "$OLD"
check "uninstall removes the app" "$(ls "$HOME/Applications")" ""
echo '{"model":"x"}' > "$SET"; ./install.sh >/dev/null 2>&1; ./uninstall.sh >/dev/null
check "no status line before, none after" "$(get)" "none"
echo '{broken' > "$SET"
if ./install.sh >/dev/null 2>&1; then r=installed; else r=stopped; fi
check "broken settings stop the install" "$r $(cat "$SET")" "stopped {broken"
rm "$SET"; ./install.sh >/dev/null 2>&1; check "works with no settings file" "$(get)" "'$BIN' --statusline"
exit $fails
