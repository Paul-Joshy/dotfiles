#!/bin/bash
# alt-e: a new Emacs window on the always-running daemon, open on the job
# dashboard. Starts the daemon first if it isn't running (-a '').
EC="$(ls /Applications/Emacs.app/Contents/MacOS/bin*/emacsclient | head -1)"
exec "$EC" -n -c -a '' -e '(+paul/new-frame-dashboard)' >/dev/null
