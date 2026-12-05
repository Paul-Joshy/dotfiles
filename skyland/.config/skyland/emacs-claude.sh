#!/bin/bash
# alt-shift-e: a new Emacs window with Claude open beside the job dashboard
# (Claude starts in the job workspace, or the running session is shown).
EC="$(ls /Applications/Emacs.app/Contents/MacOS/bin*/emacsclient | head -1)"
exec "$EC" -n -c -a '' -e '(progn (+paul/new-frame-dashboard) (+paul/claude-dwim))' >/dev/null
