#!/bin/bash
# alt-shift-e: Emacs with Claude open. A running Emacs shows Claude for the
# buffer you are in (the job dashboard starts it in the job workspace);
# otherwise Emacs starts and opens Claude once its window is up.
EC="$(ls /Applications/Emacs.app/Contents/MacOS/bin*/emacsclient 2>/dev/null | head -1)"
if [[ -n "$EC" ]] && "$EC" -e t >/dev/null 2>&1; then
    "$EC" -n -e '(+paul/claude-dwim)' >/dev/null
    exec open -a Emacs
fi
exec open -a Emacs --args --eval "(add-hook 'window-setup-hook #'+paul/claude-dwim 90)"
