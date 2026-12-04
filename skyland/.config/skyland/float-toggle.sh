#!/bin/bash
# Toggle one floating window of an app (a skyland scratchpad), like alt-minus kitty.
# usage: float-toggle.sh <name> <bundle-id> <command that opens a new window...>
# First press runs the command, remembers the window it opened (by id, so your
# other windows of that app are never taken) and parks it in scratchpad <name>;
# every press after that slides that same window in or out. Close the window
# and the next press opens a fresh one.
S="$HOME/.local/bin/skyland"
name="$1"; app="$2"; shift 2
PAD="scratch-$name"
STATE="$HOME/.cache/skyland/float/$name"
mkdir -p "${STATE%/*}"

wins() { "$S" list-windows --all --format '%{window-id}|%{app-bundle-id}|%{workspace}' |
    /usr/bin/awk -F'|' -v a="$app" '$2 == a { print $1 "|" $3 }'; }
ws_of() { wins | /usr/bin/awk -F'|' -v i="$1" '$1 == i { print $2 }'; }

new=0
id="$(cat "$STATE" 2>/dev/null)"
ws=""; [[ -n "$id" ]] && ws="$(ws_of "$id")"
if [[ -z "$ws" ]]; then
    new=1
    before="$(wins | cut -d'|' -f1)"
    "$@" </dev/null >/dev/null 2>&1 &
    disown
    id=""
    for _ in $(seq 100); do   # up to 10 s for the window to appear
        sleep 0.1
        id="$(wins | cut -d'|' -f1 | grep -vxF -f <(printf '%s\n' "$before") | head -1)"
        [[ -n "$id" ]] && break
    done
    [[ -n "$id" ]] || exit 1
    sleep 0.4   # let window rules (e.g. browsers -> workspace 2) run first
    echo "$id" > "$STATE"
    ws="$(ws_of "$id")"
fi
focused="$("$S" list-workspaces --focused)"
# New, or left on another workspace: park it in the scratchpad first.
if (( new )) || [[ "$ws" != "$PAD" && "$ws" != "$focused" ]]; then
    "$S" move-node-to-workspace --window-id "$id" "$PAD"
fi
exec "$S" scratchpad toggle "$name"
