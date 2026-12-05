;;; $DOOMDIR/config.el -*- lexical-binding: t; -*-

;; Place your private configuration here! Remember, you do not need to run 'doom
;; sync' after modifying this file!


;; Some functionality uses this to identify you, e.g. GPG configuration, email
;; clients, file templates and snippets. It is optional.
;; (setq user-full-name "John Doe"
;;       user-mail-address "john@doe.com")

;; Doom exposes five (optional) variables for controlling fonts in Doom:
;;
;; - `doom-font' -- the primary font to use
;; - `doom-variable-pitch-font' -- a non-monospace font (where applicable)
;; - `doom-big-font' -- used for `doom-big-font-mode'; use this for
;;   presentations or streaming.
;; - `doom-symbol-font' -- for symbols
;; - `doom-serif-font' -- for the `fixed-pitch-serif' face
;;
;; See 'C-h v doom-font' for documentation and more examples of what they
;; accept. For example:
;;
;;(setq doom-font (font-spec :family "Fira Code" :size 12 :weight 'semi-light)
;;      doom-variable-pitch-font (font-spec :family "Fira Sans" :size 13))
;;
;; If you or Emacs can't find your font, use 'M-x describe-font' to look them
;; up, `M-x eval-region' to execute elisp code, and 'M-x doom/reload-font' to
;; refresh your font settings. If Emacs still can't find your font, it likely
;; wasn't installed correctly. Font issues are rarely Doom issues!

;; There are two ways to load a theme. Both assume the theme is installed and
;; available. You can either set `doom-theme' or manually load a theme with the
;; `load-theme' function. This is the default:
;; Colours follow pywal: themes/doom-wal-theme.el reads ~/.cache/wal/colors.json
(setq doom-theme 'doom-wal)

(defun +paul/wal-reload ()
  "Reload the pywal theme after the palette changes (run by the wal hook)."
  (interactive)
  (load-theme 'doom-wal t))

;; This determines the style of line numbers in effect. If set to `nil', line
;; numbers are disabled. For relative line numbers, set this to `relative'.
(setq display-line-numbers-type t)

;; If you use `org' and don't want your org files in the default location below,
;; change `org-directory'. It must be set before org loads!
(setq org-directory "~/org/")


;; Whenever you reconfigure a package, make sure to wrap your config in an
;; `with-eval-after-load' block, otherwise Doom's defaults may override your
;; settings. E.g.
;;
;;   (with-eval-after-load 'PACKAGE
;;     (setq x y))
;;
;; The exceptions to this rule:
;;
;;   - Setting file/directory variables (like `org-directory')
;;   - Setting variables which explicitly tell you to set them before their
;;     package is loaded (see 'C-h v VARIABLE' to look them up).
;;   - Setting doom variables (which start with 'doom-' or '+').
;;
;; Here are some additional functions/macros that will help you configure Doom.
;;
;; - `load!' for loading external *.el files relative to this one
;; - `add-load-path!' for adding directories to the `load-path', relative to
;;   this file. Emacs searches the `load-path' when you load packages with
;;   `require' or `use-package'.
;; - `map!' for binding new keys
;;
;; To get information about any of these functions/macros, move the cursor over
;; the highlighted symbol at press 'K' (non-evil users must press 'C-c c k').
;; This will open documentation for it, including demos of how they are used.
;; Alternatively, use `C-h o' to look up a symbol (functions, variables, faces,
;; etc).
;;
;; You can also try 'gd' (or 'C-c c d') to jump to their definition and see how
;; they are implemented.

;; ── Claude Code ─────────────────────────────────────────────────────
;; SPC C (or C-c c) is the Claude prefix:
;;   c start · r send region/buffer · o send this file · x ask with file:line
;;   t toggle window · m menu of everything · k kill
;; SPC o c opens Claude for this project, or shows it if it's already running.
(use-package! claude-code
  :hook (doom-after-init . claude-code-mode)
  :config
  (map! "C-c c" claude-code-command-map
        :leader :desc "Claude" "C" claude-code-command-map)
  ;; Claude's buffer on the right, kept open until you close it
  (set-popup-rule! "^\\*claude" :side 'right :size 0.42 :select t :quit nil :ttl nil))

(defun +paul/claude-dwim ()
  "Show Claude for this project, starting it if it isn't running."
  (interactive)
  (require 'claude-code)
  (if (and (fboundp 'claude-code--find-claude-buffers-for-directory)
           (claude-code--find-claude-buffers-for-directory (claude-code--directory)))
      (claude-code-switch-to-buffer)
    (claude-code '(4))))

(map! :leader :desc "Claude" "o c" #'+paul/claude-dwim)

;; Keys in the Claude terminal go to Claude (Esc included), not to evil.
;; C-z switches evil on and off there if you want to move around.
(after! eat
  (set-evil-initial-state! 'eat-mode 'emacs))

;; ── Job hunt dashboard: what Emacs opens to ─────────────────────────
(load! "job-dashboard")
(setq initial-buffer-choice #'job-dashboard)
(map! :leader :desc "Job hunt dashboard" "o j" #'job-dashboard)

;; ── Files: - opens this file's folder in Dired (- again goes up) ──
(map! :n "-" #'dired-jump)

;; ── Server and new windows ──────────────────────────────────────────
;; Emacs runs as a daemon from login (launchd: org.gnu.emacs.daemon), and the
;; skyland keys open windows on it with emacsclient, so opening is instant.
;; Started any other way, Emacs runs the server itself.
(add-hook 'emacs-startup-hook
          (lambda () (require 'server) (unless (server-running-p) (server-start))))

(defun +paul/new-frame-dashboard ()
  "Show the dashboard in the selected frame and give it focus.
Run in a frame just made by `emacsclient -c'."
  (switch-to-buffer (job-dashboard))
  (select-frame-set-input-focus (selected-frame)))

;; ── Find any file under ~, Telescope-style (SPC z; C-u SPC z picks the folder) ──
(after! consult
  (setq consult-fd-args
        '((if (executable-find "fdfind" 'remote) "fdfind" "fd")
          "--color=never --full-path --absolute-path --hidden --type f"
          "--exclude .git --exclude Library --exclude node_modules --exclude .cache"
          "--exclude .Trash --exclude go --exclude .cargo --exclude .rustup --exclude .npm"
          "--exclude .codex --exclude .local/share"
          ;; big folders of photos and app data in Documents (they made every search take 2 s)
          "--exclude Documents/immich-app --exclude Documents/google*backup/photos --exclude Documents/Codex")))

(defun +paul/find-file-anywhere (&optional ask)
  "Find a file under your home folder as you type. With C-u, ask for the folder."
  (interactive "P")
  (consult-fd (if ask (read-directory-name "Search in: ") "~/")))

(map! :leader :desc "Find a file anywhere" "z" #'+paul/find-file-anywhere)

;; ── Blog: ~/blog, published to paul-joshy.github.io (SPC n w) ───────
(load! "blog")
;; Camera reel (/camera-reel/): the photos in the Immich album "blog",
;; stored on Neocities. Set to nil to switch it off.
(setq +blog-photos-album "blog")

;; ── Files: plain Dired with Vim keys ────────────────────────────────
;; Dired shows just the file names; press ( to toggle the details
(add-hook 'dired-mode-hook #'dired-hide-details-mode)

(setq delete-by-moving-to-trash t        ; deleted files go to the Trash
      dired-dwim-target t                ; copy/move suggests the other Dired window
      dired-kill-when-opening-new-dired-buffer t)   ; one Dired buffer, not one per folder

;; Doom's own Vim keys for Dired (evil-collection) are set up when Dired first opens;
;; these go on right after, so they win
(defun +paul/dired-keys-h (mode &rest _)
  (when (eq mode 'dired)
    (map! :map dired-mode-map
          :n "-"   #'dired-up-directory
          :n "h"   #'dired-up-directory
          :n "l"   #'dired-find-file
          :n "RET" #'dired-find-file
          :n "d"   #'dired-flag-file-deletion
          :n "x"   #'dired-do-flagged-delete
          :n "D"   #'dired-do-delete
          :n "m"   #'dired-mark
          :n "u"   #'dired-unmark
          :n "U"   #'dired-unmark-all-marks
          :n "R"   #'dired-do-rename
          :n "C"   #'dired-do-copy
          :n "a"   #'dired-create-empty-file
          :n "+"   #'dired-create-directory
          :n "i"   #'dired-toggle-read-only
          :n "("   #'dired-hide-details-mode
          :n "gr"  #'revert-buffer
          :n "q"   #'quit-window)))
(add-hook 'evil-collection-setup-hook #'+paul/dired-keys-h)

;; SPC . opens this file's folder too
(map! :leader :desc "This folder" "." #'dired-jump)

;; ── This setup is written in config.org ──────────────────────────────
;; Saving config.org writes init.el, config.el, blog.el and the rest from it.
(defun +paul/tangle-config-h ()
  "After saving config.org, write every file from its code blocks."
  (when (and buffer-file-name
             (string= (file-truename buffer-file-name)
                      (file-truename (expand-file-name "config.org" doom-user-dir))))
    (let ((org-confirm-babel-evaluate nil)
          (inhibit-message t))
      (org-babel-tangle))
    (message "config.org: files written. Restart Emacs to use them (doom sync first if init.el or packages.el changed)")))
(add-hook 'after-save-hook #'+paul/tangle-config-h)
