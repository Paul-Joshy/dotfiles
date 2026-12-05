# Reference

## Packages and paths

Every package mirrors `$HOME`. Stow links each file to the same path under your home folder.

| Package | Files it links |
|---|---|
| `bat` | `~/.config/bat/config` |
| `btop` | `~/.config/btop/btop.conf` |
| `doom` | `~/.config/doom/{init,config,packages}.el`, `job-dashboard.el`, `oil.el`, `blog.el`, `neocities-sync.rb`, `themes/doom-wal-theme.el` |
| `ghostty` | `~/.config/ghostty/config.toml` |
| `htop` | `~/.config/htop/htoprc` |
| `kitty` | `~/.config/kitty/kitty.conf` |
| `nvim` | `~/.config/nvim/init.lua`, `nvim-pack-lock.json` |
| `qutebrowser` | `~/.config/qutebrowser/config.py`, `greasemonkey/`, `styles/` |
| `scripts` | `~/.local/bin/*` (see [Scripts](#scripts)) |
| `skyland` | `~/.config/skyland/skyland.toml`, layout, scratchpad and Emacs scripts, `themes/` |
| `skylandbar` | `~/.config/skylandbar/skylandbar.toml`, `themes/liquid-glass.toml` |
| `wal` | `~/.config/wal/templates/`, `~/.config/wal/scripts/{skylandbar,browsers}` |
| `yazi` | `~/.config/yazi/{yazi,keymap}.toml`, `init.lua`, `plugins/`, wallpaper helpers |
| `zathura` | `~/.config/zathura/zathurarc` |
| `zsh` | `~/.zshenv` (sets `ZDOTDIR`), `~/.config/zsh/.zshrc` |

## Skyland keybindings

Main mode. `alt` is the Option key.

| Keys | Action |
|---|---|
| `alt-h` `alt-j` `alt-k` `alt-l` | Focus left, down, up, right |
| `alt-shift-h/j/k/l` | Move the window left, down, up, right |
| `alt-1` ... `alt-9` | Go to workspace 1 to 9 |
| `alt-shift-1` ... `alt-shift-9` | Send the window to workspace 1 to 9 |
| `alt-tab` | Previous workspace |
| `alt-shift-tab` | Move the workspace to the next monitor |
| `alt-shift-m` | Move the window to the next monitor |
| `alt-shift-f` | Fullscreen without outer gaps |
| `alt-minus` | Toggle the floating kitty scratchpad |
| `alt-shift-minus` / `alt-equal` | Shrink / grow the window |
| `alt-shift-t` | Master layout for this workspace |
| `alt-shift-enter` | Swap with the master window |
| `alt-shift-v` | Floating layout for this workspace |
| `alt-shift-r` | `skyland env` |
| `alt-enter` | New tiled kitty window |
| `alt-e` | Open Emacs (starts on the job dashboard) |
| `alt-shift-e` | Open Emacs with Claude showing |
| `alt-shift-space` | Open Terminal |
| `alt-b` / `alt-z` / `alt-s` | Open Brave / Zen / Safari |
| `alt-shift-b` / `alt-shift-z` / `alt-shift-s` | Toggle a floating Brave / Zen / Safari window |
| `alt-shift-o` | Toggle hover focus |
| `alt-d` | Cyberdeck launcher |
| `alt-shift-d` / `alt-shift-a` / `alt-shift-n` | Cyberdeck HUD / audio / messages |
| `alt-shift-;` | Enter service mode |

Service mode (after `alt-shift-;`):

| Keys | Action |
|---|---|
| `esc` | Reload the config and return to main mode |
| `backspace` | Close every window except the focused one |
| `alt-shift-h/j/k/l` | Join with the window on that side |

## Doom Emacs

Emacs runs as a daemon, so `alt-e` and `alt-shift-e` open a window on it instantly with `emacsclient` (if no daemon is running, the first press starts one). Its theme, `doom-wal`, takes its colours from the current pywal palette and reloads when `wal` runs.

Emacs opens to the job-hunt dashboard, which reads `~/Documents/ai-job-search` (the tracker CSV and `STATUS.md`) and never writes to it.

| Keys | Action |
|---|---|
| `SPC o j` | Job-hunt dashboard |
| `RET` / `s` / `t` / `c` / `o` / `gr` | On the dashboard: open the link at point / STATUS.md / tracker / Claude in the job workspace / jobberwocky / refresh |
| `SPC o c` | Show Claude for this project, starting it if needed |
| `SPC C` (or `C-c c`) then `r` / `o` / `x` / `t` / `m` | Send region or buffer / send this file / ask with file and line / toggle the panel / all commands |
| `SPC f z` / `SPC f Z` | Pick a frequent directory (zoxide), then a file in it / open it as an editable list. Directories opened in Emacs are added to zoxide, so `z` in the shell knows them too |
| `SPC n w` then `n` / `N` / `d` / `m` | Website: new blog post / new page anywhere (e.g. `notes/recipes`) / new private draft / move this draft into `posts/` |
| `SPC n w s` / `SPC n w i` | Set your status (the pill on every page) / insert an image into this page (album photos, or `f` for any file, metadata stripped) |
| `SPC n w` then `v` / `p` / `o` | Blog: preview on localhost / publish (build, commit, push) / open the live site. Saving any post in `posts/` also publishes; drafts never do |
| `-` | Open this file's directory as an editable list; in a directory, go up |
| `RET` | Open the file or directory at point |
| `dd` / `o` | Mark for deletion / new file (end with `/` for a directory) |
| `:w` / `C-c C-k` / `q` | Apply renames, moves and deletions / discard / close |

The whole website (https://accapaula.neocities.org) lives in `~/blog/site/` as Org: `page.org` becomes `/page.html`, `folder/index.org` becomes `/folder/`, at any depth. Anything that isn't Org (images, CSS, hand-written HTML pages with scripts) is published as it is. Blog sections (`site/posts/` for Paul, `site/claudes-corner/` for Claude) each get dated posts, a generated list and their own RSS feed; add more in `+blog-sections`. `drafts/` is never pushed. Saving any page publishes; the upload (`neocities-sync.rb --root`) refuses to delete more than 10 files at once.

The camera reel (`/camera-reel/`, formerly `/immich-corner/`) shows the photos in the Immich album "blog": publishing refreshes a local copy when Immich is running (web-size copies, no location data), stores the photos on Neocities and never in git, and keeps the last copy when Immich is off.

Every post gets a standard footer automatically (older and newer posts, a closing line, the date). Change any part from the post itself with a keyword line; leave it out to keep the default:

| Keyword | Does |
|---|---|
| `#+back: Thanks for reading! Tap here to go [[/][back home]].` | The closing line. With a link in it, used as written; without one, the whole line links to `#+back_url`. `none` hides it |
| `#+back_url: /` | Where a plain `#+back` line points (default: the post list) |
| `#+older:` / `#+newer:` | Replace the automatic older/newer link with your own (an Org link), or `none` |
| `#+nav: none` or `show` | Links at the top (posts show them, other pages don't) |
| `#+tab:` | Browser tab text, when it should differ from the title |
| `#+redirect_from: /old.html` | Old addresses that should send visitors here |
| `#+unlisted: t` | Published, but not in the post list or the feed |

Links starting with `/` point at the site root, e.g. `[[/][home]]`.

Rename a file by editing its name; type `sub/name` to move it. Deletions ask for confirmation when you save.

## Yazi keybindings

| Keys | Action |
|---|---|
| `Ctrl-w` | Set the hovered image as wallpaper and retheme with pywal |
| `m` `w` | Move selected files to `~/Downloads/wallpapers/` |
| `m` `d` | Move selected files to `~/Documents/` |
| `o` | Open the selected file |

## Scripts

All live in `scripts/.local/bin/`.

| Script | Usage | What it does |
|---|---|---|
| `wallpaper-wal` | `wallpaper-wal <image>` | Sets the wallpaper, generates a pywal palette, rewrites Ghostty's colours, updates yazi, Skyland and Skylandbar |
| `wallpaper-with-wal` | `wallpaper-with-wal <image>` | Earlier, simpler version of `wallpaper-wal` |
| `wallpaper` | `wallpaper <image>...` | Sets the wallpaper only |
| `wal-apply-all` | `wal-apply-all <image>` | Generates a palette and reloads kitty, the bar and yazi |
| `wal-reload` | `wal-reload` | Reapplies the current palette without changing the wallpaper |
| `emacs` | `emacs [args]` | Runs Emacs.app (the Homebrew `emacs-mac` build is broken) |
| `skylandbar-network-speed` | run by Skylandbar | Updates the bar's upload and download rates from macOS interface counters |
| `jrnl-fzf` | `jrnl-fzf [query]` | Fuzzy-finds whole jrnl entries and copies the chosen one to the clipboard |

## Selected shell aliases

From `zsh/.config/zsh/.zshrc`.

| Alias | Expands to |
|---|---|
| `cd` | `z` (zoxide) |
| `ls` | `lsd -lah` |
| `cat`, `less` | `bat` |
| `r` | `ranger` |
| `zshrc` | Edit and reload the shell config |
| `nvimrc` | Edit the Neovim config |
| `appid` | List every window's bundle id (for Skyland rules) |
| `jj`, `je` | `jrnl`, `jrnl --edit` |
