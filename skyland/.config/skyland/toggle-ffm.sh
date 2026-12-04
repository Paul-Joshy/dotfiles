#!/bin/bash
# Toggle hover focus (focus-follows-mouse) without editing the config by hand.
# Bound to alt-shift-o in skyland.toml.
set -euo pipefail

CONFIG="$HOME/.config/skyland/skyland.toml"
SKYLAND="$HOME/.local/bin/skyland"

if grep -q '^focus-follows-mouse.enabled = true' "$CONFIG"; then
    /usr/bin/sed -i '' 's/^focus-follows-mouse.enabled = true/focus-follows-mouse.enabled = false/' "$CONFIG"
    state=off
else
    /usr/bin/sed -i '' 's/^focus-follows-mouse.enabled = false/focus-follows-mouse.enabled = true/' "$CONFIG"
    state=on
fi

"$SKYLAND" reload-config
/usr/bin/osascript -e "display notification \"Hover focus is now $state\" with title \"skyland\""
