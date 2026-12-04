#!/bin/bash
# alt-minus: toggle one floating kitty (a skyland scratchpad named "kitty").
# First press opens a kitty window titled "kitty-float" and parks it in the
# scratchpad; every press after that slides that same window in or out.
S="$HOME/.local/bin/skyland"
KITTY=/Applications/kitty.app/Contents/MacOS/kitty
PAD=scratch-kitty

find_win() { "$S" list-windows --all --format '%{window-id}|%{window-title}|%{workspace}' |
    /usr/bin/awk -F'|' '$2 == "kitty-float" { print $1 "|" $3; exit }'; }

new=0
win="$(find_win)"
if [[ -z "$win" ]]; then
    new=1
    "$KITTY" --single-instance --detach --title kitty-float
    for _ in $(seq 50); do sleep 0.1; win="$(find_win)"; [[ -n "$win" ]] && break; done
    [[ -n "$win" ]] || exit 1
fi
id="${win%%|*}"; ws="${win#*|}"
focused="$("$S" list-workspaces --focused)"
# Not parked and not showing here (new, or left on another workspace): park it.
if (( new )) || [[ "$ws" != "$PAD" && "$ws" != "$focused" ]]; then
    "$S" move-node-to-workspace --window-id "$id" "$PAD"
fi
exec "$S" scratchpad toggle kitty
