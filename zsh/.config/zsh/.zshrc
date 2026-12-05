# ── PATH ──────────────────────────────────────────────────────────────
# `typeset -U` keeps each entry once, so re-sourcing this file never
# piles up duplicates. Earlier entries win.
typeset -U path
path=(
  "$HOME/.local/bin"
  "$HOME/.cargo/bin"          # Rust: binaries from `cargo install`
  "$HOME/.config/emacs/bin"   # Doom Emacs: the `doom` command
  /opt/homebrew/lib/ruby/gems/4.0.0/bin   # Ruby gems, e.g. `neocities`
  "$HOME/.opencode/bin"
  $path
  "$HOME/go/bin"              # Go: binaries from `go install`
  "$HOME/.docker/bin"         # Docker Desktop
)
export PATH

export EDITOR=nvim
export VISUAL=nvim

# ── History ───────────────────────────────────────────────────────────
HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=10000
setopt HIST_IGNORE_ALL_DUPS HIST_FIND_NO_DUPS HIST_REDUCE_BLANKS
setopt INC_APPEND_HISTORY EXTENDED_HISTORY

# ── Completion ────────────────────────────────────────────────────────
autoload -Uz compinit
compinit
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' rehash true

[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

# ── Prompt ────────────────────────────────────────────────────────────
autoload -Uz vcs_info
precmd() { vcs_info }
zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:git:*' check-for-changes true
zstyle ':vcs_info:git:*' check-for-untracked-files true
zstyle ':vcs_info:git:*' stagedstr ' +'
zstyle ':vcs_info:git:*' unstagedstr ' *'
zstyle ':vcs_info:git:*' untrackedstr ' ?'
zstyle ':vcs_info:git:*' formats ' %F{240}(%b%c%u)%f'
zstyle ':vcs_info:git:*' actionformats ' %F{240}(%b|%a%c%u)%f'

setopt PROMPT_SUBST
PROMPT='%F{blue}%~${vcs_info_msg_0_}%f %F{green}❯%f '

# ── Plugins and tools ─────────────────────────────────────────────────
source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh 2>/dev/null
source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh 2>/dev/null
source <(fzf --zsh)
eval "$(zoxide init zsh)"

export BAT_THEME="Dracula"
export MANROFFOPT="-c"

# ── Aliases ───────────────────────────────────────────────────────────
# Shell and editors
alias zshrc="nvim ~/.config/zsh/.zshrc && source ~/.config/zsh/.zshrc"
alias nvimrc="nvim ~/.config/nvim/init.lua"

# Replacements for standard commands
alias cd="z"
alias ls="lsd"
alias l="ls"
alias cat="bat --style=plain"
alias less="bat"
alias man="batman"
alias b="buku -t"

# Files and apps
alias ranger="source ranger"
alias r="ranger"
alias zathura="zathura -p /opt/homebrew/lib/zathura"
alias appid="skyland list-windows --all --format '%{app-bundle-id}'"

# Git
alias ginit="git init && git add . && git commit -am 'init' && git status"
alias gupdate="git add . && git commit -am 'update' && git status"

# Journal
alias jj="jrnl"
alias je="jrnl --edit"

# Misc
alias om="opencode mini --continue"
alias jobberwocky="$HOME/dev/jobberwocky/bin/jobberwocky"
alias q="pmset displaysleepnow"
alias sd="sudo shutdown -h now"

# ── Functions ─────────────────────────────────────────────────────────
# yazi, then cd to the directory it was in on exit
y() {
  local tmp cwd
  tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
  yazi "$@" --cwd-file="$tmp"
  if cwd="$(command cat -- "$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
    builtin cd -- "$cwd"
  fi
  rm -f -- "$tmp"
}

sky() {
  /opt/homebrew/opt/skyland/libexec/.build/Skyland.app/Contents/MacOS/Skyland "$@"
}

# Focus a window with aerospace, picked in fzf
ff() {
  aerospace list-windows --all | fzf --bind 'enter:execute(bash -c "aerospace focus --window-id {1}")+abort'
}

# Set the desktop wallpaper on every display
wallpaper() {
  if [[ -z "$1" ]]; then
    echo "Usage: wallpaper /path/to/image"
    return 1
  fi
  local image_path="${1:A}"
  if [[ ! -f "$image_path" ]]; then
    echo "Error: File not found: $1"
    return 1
  fi
  osascript - "$image_path" <<'APPLESCRIPT'
on run argv
    set imagePath to item 1 of argv
    tell application "System Events"
        tell every desktop to set picture to imagePath
    end tell
end run
APPLESCRIPT
}

# pywal: use the installed `wal`, or run it through pipx
wal() {
  if (( $+commands[wal] )); then
    command wal "$@"
  else
    pipx run pywal "$@"
  fi
}

# Set your WhatsApp "About" text
waabout() {
  if [ "$#" -eq 0 ]; then
    printf 'Usage: waabout "About text"\n' >&2
    return 2
  fi
  whatshell profile set-about "$*" --json
}

# rAnDoMiZe letter case
randomize() {
  perl -pe 's/([a-zA-Z])/rand()>0.5?uc($&):lc($&)/ge'
}

bk() {
  buku --nostdin --np -p -f 4 2>/dev/null |
    fzf --delimiter='\t' --with-nth=3,4 --multi --query="$*" \
        --preview='echo {3}; echo; echo {4}; echo; echo {2}' --preview-window=down,5,wrap |
    cut -f1 | while read -r id; do buku --nostdin --np -o "$id"; done
}

# kitty single-instance windows launched from Dock/AeroSpace inherit cwd "/": start in ~ instead
[[ -n "$KITTY_WINDOW_ID" && "$PWD" == "/" ]] && builtin cd ~
