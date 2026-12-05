;;; doom-wal-theme.el --- Doom theme from the current pywal palette -*- lexical-binding: t; no-byte-compile: t; -*-
;;
;; Colours come from ~/.cache/wal/colors.json each time the theme loads, so
;; `+paul/wal-reload' (run by the wal hook) picks up a new wallpaper's palette.
;; pywal's colour1-6 are not guaranteed to be red, green and so on; they are
;; the wallpaper's tones, used in the slots a terminal would use them.

(require 'doom-themes)
(require 'json)

(defvar doom-wal-colors-file (expand-file-name "~/.cache/wal/colors.json"))

(defvar doom-wal--data nil "The palette read when the theme last loaded.")
(setq doom-wal--data
      (when (file-readable-p doom-wal-colors-file)
        (with-temp-buffer
          (insert-file-contents doom-wal-colors-file)
          (json-parse-buffer :object-type 'alist))))

(defun doom-wal--hex (key fallback)
  (or (alist-get key (alist-get 'special doom-wal--data))
      (alist-get key (alist-get 'colors doom-wal--data))
      fallback))

(defun doom-wal--c (key fallback)
  "KEY's colour in the (gui 256 tty) form Doom palettes use."
  (let ((hex (doom-wal--hex key fallback))) (list hex hex hex)))

(defun doom-wal--mix (a b alpha)
  "Blend colour keys A and B, ALPHA of A."
  (let ((hex (doom-blend (doom-wal--hex a "#888888") (doom-wal--hex b "#888888") alpha)))
    (list hex hex hex)))

(def-doom-theme doom-wal
  "The current pywal palette."
  :family 'doom-wal
  :background-mode 'dark

  ((bg         (doom-wal--c 'background "#1e1e2e"))
   (fg         (doom-wal--c 'foreground "#cdd6f4"))
   (bg-alt     (doom-darken bg 0.3))
   (fg-alt     (doom-wal--mix 'foreground 'background 0.55))

   (base0      (doom-darken bg 0.45))
   (base1      (doom-darken bg 0.2))
   (base2      (doom-wal--mix 'foreground 'background 0.05))
   (base3      (doom-wal--mix 'foreground 'background 0.1))
   (base4      (doom-wal--mix 'foreground 'background 0.25))
   (base5      (doom-wal--mix 'foreground 'background 0.4))
   (base6      (doom-wal--mix 'foreground 'background 0.55))
   (base7      (doom-wal--mix 'foreground 'background 0.75))
   (base8      (doom-lighten fg 0.3))

   (grey       (doom-wal--c 'color8 "#6c7086"))
   (red        (doom-wal--c 'color1 "#f38ba8"))
   (green      (doom-wal--c 'color2 "#a6e3a1"))
   (yellow     (doom-wal--c 'color3 "#f9e2af"))
   (blue       (doom-wal--c 'color4 "#89b4fa"))
   (magenta    (doom-wal--c 'color5 "#cba6f7"))
   (cyan       (doom-wal--c 'color6 "#89dceb"))
   (orange     (doom-wal--mix 'color1 'color3 0.5))
   (teal       (doom-wal--mix 'color2 'color6 0.5))
   (violet     (doom-wal--mix 'color4 'color5 0.5))
   (dark-blue  (doom-darken blue 0.3))
   (dark-cyan  (doom-darken cyan 0.3))

   (highlight      cyan)
   (vertical-bar   base0)
   (selection      dark-blue)
   (builtin        magenta)
   (comments       base5)
   (doc-comments   (doom-lighten base5 0.25))
   (constants      violet)
   (functions      cyan)
   (keywords       blue)
   (methods        cyan)
   (operators      blue)
   (type           yellow)
   (strings        green)
   (variables      (doom-lighten magenta 0.3))
   (numbers        orange)
   (region         (doom-wal--mix 'foreground 'background 0.18))
   (error          red)
   (warning        yellow)
   (success        green)
   (vc-modified    orange)
   (vc-added       green)
   (vc-deleted     red)

   (modeline-fg              fg)
   (modeline-fg-alt          base5)
   (modeline-bg              (doom-darken bg-alt 0.1))
   (modeline-bg-alt          (doom-darken bg-alt 0.2))
   (modeline-bg-inactive     bg-alt)
   (modeline-bg-inactive-alt (doom-darken bg-alt 0.1)))

  ;; Face overrides
  (((line-number &override) :foreground base4)
   ((line-number-current-line &override) :foreground fg)
   (mode-line :background modeline-bg :foreground modeline-fg)
   (mode-line-inactive :background modeline-bg-inactive :foreground modeline-fg-alt)
   (doom-modeline-bar :background highlight)
   (minibuffer-prompt :foreground highlight)))

;;; doom-wal-theme.el ends here
