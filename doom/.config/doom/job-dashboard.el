;;; job-dashboard.el --- the buffer Emacs opens to: where the job hunt stands -*- lexical-binding: t; -*-
;;
;; Reads the ai-job-search workspace and shows this week's applications against
;; the target, the pipeline, interviews, the latest applications and the open
;; "Next actions" from STATUS.md. Nothing here writes to the workspace.
;;
;; Keys: RET open the link at point · s STATUS.md · t tracker CSV
;;       c Claude in the job workspace · o jobberwocky (in kitty) · gr refresh

(require 'seq)
(require 'subr-x)

(defvar job-dashboard-dir (expand-file-name "~/Documents/ai-job-search/")
  "The ai-job-search workspace.")
(defvar job-dashboard-weekly-target 15
  "Applications to aim for each week (Monday to Sunday).")
(defvar job-dashboard-jobberwocky (expand-file-name "~/dev/jobberwocky/bin/jobberwocky")
  "The jobberwocky TUI, opened in kitty by `o'.")
(defvar job-dashboard-buffer-name "*job hunt*")

;;; Reading the workspace

(defun job-dashboard--file (name) (expand-file-name name job-dashboard-dir))

(defun job-dashboard--parse-csv (file)
  "Rows of FILE as lists of strings. Handles quoted fields with commas,
doubled quotes and newlines."
  (with-temp-buffer
    (insert-file-contents file)
    (goto-char (point-min))
    (let (rows row field quoted)
      (while (not (eobp))
        (let ((c (char-after)))
          (cond
           (quoted
            (cond ((and (eq c ?\") (eq (char-after (1+ (point))) ?\"))
                   (push ?\" field) (forward-char 1))
                  ((eq c ?\") (setq quoted nil))
                  (t (push c field))))
           ((eq c ?\") (setq quoted t))
           ((eq c ?,) (push (concat (nreverse field)) row) (setq field nil))
           ((eq c ?\r))
           ((eq c ?\n)
            (push (concat (nreverse field)) row)
            (push (nreverse row) rows)
            (setq row nil field nil))
           (t (push c field))))
        (forward-char 1))
      (when (or field row)
        (push (concat (nreverse field)) row)
        (push (nreverse row) rows))
      (nreverse rows))))

(defun job-dashboard--applications ()
  "Tracker rows as alists keyed by column name."
  (let ((file (job-dashboard--file "job_search_tracker.csv")))
    (when (file-readable-p file)
      (let* ((rows (job-dashboard--parse-csv file))
             (header (car rows)))
        (seq-keep (lambda (row)
                    (when (> (length row) 1) (seq-mapn #'cons header row)))
                  (cdr rows))))))

(defun job-dashboard--get (app key) (or (alist-get key app nil nil #'equal) ""))

(defun job-dashboard--next-actions ()
  "Open checklist items from section 4 of STATUS.md."
  (let ((file (job-dashboard--file "STATUS.md")))
    (when (file-readable-p file)
      (with-temp-buffer
        (insert-file-contents file)
        (goto-char (point-min))
        (when (re-search-forward "^## 4\\." nil t)
          (let ((end (save-excursion (if (re-search-forward "^## " nil t) (point) (point-max))))
                items)
            (while (re-search-forward "^[ \t]*- \\[ \\] \\(.*\\)$" end t)
              (push (replace-regexp-in-string "\\*\\*\\|`" "" (match-string 1)) items))
            (nreverse items)))))))

(defun job-dashboard--week-start ()
  "This week's Monday as YYYY-MM-DD."
  (let* ((dow (decoded-time-weekday (decode-time)))   ; 0 = Sunday
         (back (mod (- dow 1) 7)))
    (format-time-string "%Y-%m-%d" (time-subtract nil (days-to-time back)))))

;;; Drawing

(defface job-dashboard-heading '((t :inherit font-lock-keyword-face :weight bold))
  "Section headings.")
(defface job-dashboard-dim '((t :inherit shadow)) "Secondary text.")

(defun job-dashboard--heading (text)
  (insert "\n  " (propertize text 'face 'job-dashboard-heading) "\n"))

(defun job-dashboard--fit (text)
  (truncate-string-to-width text (max 40 (- (window-width) 8)) nil nil "…"))

(defun job-dashboard--app-line (app)
  (let* ((url (job-dashboard--get app "source"))
         (fit (job-dashboard--get app "fit_rating"))
         (label (format "%s  %s — %s"
                        (job-dashboard--get app "date")
                        (job-dashboard--get app "company")
                        (job-dashboard--get app "role"))))
    (insert "    ")
    (if (string-prefix-p "http" url)
        (insert-text-button (job-dashboard--fit label)
                            'action (lambda (_) (browse-url url))
                            'help-echo url 'follow-link t)
      (insert (job-dashboard--fit label)))
    (unless (string-empty-p fit)
      (insert (propertize (format "  fit %s" fit) 'face 'job-dashboard-dim)))
    (insert "\n")))

(defun job-dashboard--file-line (file label &optional note)
  "A line that opens FILE when you press RET on it."
  (insert "    ")
  (insert-text-button (job-dashboard--fit label)
                      'action (lambda (_) (find-file file)) 'follow-link t 'help-echo file)
  (when note (insert (propertize (concat "  " note) 'face 'job-dashboard-dim)))
  (insert "\n"))

(defun job-dashboard--work ()
  (let* ((apps (job-dashboard--applications))
         (monday (job-dashboard--week-start))
         (done (seq-count (lambda (a) (and (not (string< (job-dashboard--get a "date") monday))
                                           (not (equal (job-dashboard--get a "status") "drafted"))))
                          apps))
         (target job-dashboard-weekly-target)
         (statuses (seq-group-by (lambda (a) (job-dashboard--get a "status")) apps))
         (actions (job-dashboard--next-actions)))
    (job-dashboard--heading "💼 Work")
    (if (null apps)
        (insert "    No tracker found\n")
      (let* ((cells 15) (filled (min cells (/ (* cells done) (max 1 target)))))
        (insert (format "    📈 This week  %d / %d  " done target)
                (propertize (make-string filled ?█) 'face (if (>= done target) 'success 'warning))
                (propertize (make-string (- cells filled) ?░) 'face 'job-dashboard-dim) "\n"))
      (insert (propertize (concat "    🗂  " (mapconcat (lambda (g) (format "%s %d" (car g) (length (cdr g))))
                                                    (seq-sort-by (lambda (g) (- (length (cdr g)))) #'< statuses)
                                                    " · ")
                                  "\n")
                          'face 'job-dashboard-dim)))
    (dolist (item (seq-take actions 3))
      (insert "    🎯 " (job-dashboard--fit item) "\n"))))

(defvar job-dashboard-site "https://accapaula.neocities.org/")
(defvar job-dashboard-now-photo (expand-file-name "~/.cache/now-photo.jpg")
  "Local copy of the /now page's photo (from p, pm, ss or cam).")

(defun job-dashboard--refresh-photo ()
  "Fetch the live /now photo in the background; redraw the page if it changed."
  (unless (get-process "now-photo")
    (let ((f job-dashboard-now-photo))
      (make-process
       :name "now-photo" :noquery t
       :command (list "sh" "-c"
                      (format (concat "t=$(curl -fsS --max-time 8 '%supdates.json?t='$(date +%%s) | python3 -c 'import sys,json; print((json.load(sys.stdin).get(\"photo\") or {}).get(\"time\",\"\"))') || exit 1; "
                                      "[ -n \"$t\" ] || exit 1; [ \"$t\" = \"$(cat '%s.time' 2>/dev/null)\" ] && exit 2; "
                                      "curl -fsS --max-time 20 -o '%s.tmp' '%snow/photo.jpg?v='\"$t\" && mv '%s.tmp' '%s' && printf %%s \"$t\" > '%s.time'")
                              job-dashboard-site f f job-dashboard-site f f f))
       :sentinel (lambda (proc _)
                   (when (and (eq (process-status proc) 'exit) (zerop (process-exit-status proc))
                              (get-buffer job-dashboard-buffer-name))
                     (with-current-buffer job-dashboard-buffer-name (job-dashboard-refresh))))))))

(defun job-dashboard--photo ()
  "The latest /now photo, small, with how long ago it was taken."
  (when (file-exists-p job-dashboard-now-photo)
    (let* ((tf (concat job-dashboard-now-photo ".time"))
           (when (and (file-exists-p tf) (with-temp-buffer (insert-file-contents tf) (buffer-string))))
           (img (create-image (with-temp-buffer (set-buffer-multibyte nil)
                                                (insert-file-contents-literally job-dashboard-now-photo) (buffer-string))
                              nil t :max-width 320 :max-height 220)))
      (insert "    📷 " (propertize (if when (concat "latest photo, " (substring when 0 16)) "latest photo") 'face 'job-dashboard-dim) "\n    ")
      (insert-image img "[photo]")
      (insert "\n"))))

(defun job-dashboard--blog ()
  (job-dashboard--heading "✍️ Blog")
  (let ((status (and (fboundp '+blog--current-status) (+blog--current-status)))
        (drafts (seq-filter #'file-regular-p
                            (directory-files (expand-file-name "~/blog/drafts/") t "\\.org\\'")))
        (posts (and (fboundp '+blog--listed-posts) (ignore-errors (+blog--listed-posts "posts")))))
    (insert "    💬 " (propertize "status " 'face 'job-dashboard-dim)
            (if status (cdr status) (propertize "none (SPC m s)" 'face 'job-dashboard-dim)) "\n")
    (job-dashboard--photo)
    (insert (propertize (format "    📝 drafts (%d)\n" (length drafts)) 'face 'job-dashboard-dim))
    (dolist (f (seq-take (seq-sort-by (lambda (f) (file-attribute-modification-time (file-attributes f)))
                                      (lambda (a b) (time-less-p b a)) drafts)
                         3))
      (job-dashboard--file-line f (file-name-base f)))
    (when posts
      (insert (propertize "    📰 latest posts\n" 'face 'job-dashboard-dim))
      (let ((project (assoc "blog-posts" org-publish-project-alist)))
        (dolist (f (seq-take posts 3))
          (job-dashboard--file-line f (org-publish-find-title f project)
                                    (format-time-string "%-d %b" (org-publish-find-date f project))))))))

(defvar job-dashboard-keys
  '(("SPC n" . "📝 new draft")      ("SPC p" . "🚀 publish")
    ("SPC x" . "🙈 unpublish")      ("SPC i" . "🖼  insert image")
    ("SPC s" . "💬 set status")     ("SPC t" . "🚿 post a thought")
    ("-" . "📂 this folder")        ("SPC ." . "🗄  file manager")
    ("SPC z" . "🧭 jump to folder") ("SPC o c" . "🤖 Claude")
    ("SPC C r" . "📤 send to Claude") ("SPC o j" . "🏠 this page"))
  "Keys shown on the startpage, in pairs per row.")

(defun job-dashboard--keys ()
  (job-dashboard--heading "⌨️ Keys")
  (let ((keys job-dashboard-keys))
    (while keys
      (let ((a (pop keys)) (b (pop keys)))
        (insert "    " (propertize (format "%-8s" (car a)) 'face 'font-lock-keyword-face)
                (truncate-string-to-width (cdr a) 20 nil ?\s)
                (if b (concat (propertize (format "%-8s" (car b)) 'face 'font-lock-keyword-face) (cdr b)) "")
                "\n")))))

(defun job-dashboard--render ()
  (let ((inhibit-read-only t))
    (erase-buffer)
    (insert "\n  " (propertize (format-time-string "🎄 %A %-d %B") 'face '(:inherit job-dashboard-heading :height 1.4)) "\n")
    (job-dashboard--work)
    (job-dashboard--blog)
    (job-dashboard--keys)
    (job-dashboard--refresh-photo)
    (insert "\n  " (propertize "on this page: RET open · s STATUS.md · t tracker · c Claude · gr refresh"
                               'face 'job-dashboard-dim) "\n")
    (goto-char (point-min))))

;;; Commands

(defun job-dashboard-refresh ()
  "Redraw the dashboard from the workspace files."
  (interactive)
  (let ((line (line-number-at-pos)))
    (job-dashboard--render)
    (forward-line (1- line))))

(defun job-dashboard-status () (interactive) (find-file (job-dashboard--file "STATUS.md")))
(defun job-dashboard-tracker () (interactive) (find-file (job-dashboard--file "job_search_tracker.csv")))

(defun job-dashboard-claude ()
  "Open Claude in the job workspace."
  (interactive)
  (let ((default-directory job-dashboard-dir))
    (+paul/claude-dwim)))

(defun job-dashboard-jobberwocky ()
  "Open jobberwocky in a new kitty window."
  (interactive)
  (start-process "jobberwocky" nil "/Applications/kitty.app/Contents/MacOS/kitty"
                 "--single-instance" "--detach" "--directory" job-dashboard-dir
                 job-dashboard-jobberwocky))

(defun job-dashboard-ret ()
  "Open the link at point, or move down a line."
  (interactive)
  (if (button-at (point)) (push-button) (forward-line 1)))

(define-derived-mode job-dashboard-mode special-mode "Job hunt"
  "The job hunt dashboard."
  (setq-local truncate-lines t
              cursor-type 'bar)
  (setq default-directory job-dashboard-dir))

(map! :map job-dashboard-mode-map
      :n "RET" #'job-dashboard-ret
      :n "s"   #'job-dashboard-status
      :n "t"   #'job-dashboard-tracker
      :n "c"   #'job-dashboard-claude
      :n "o"   #'job-dashboard-jobberwocky
      :n "gr"  #'job-dashboard-refresh
      "RET" #'job-dashboard-ret
      "s" #'job-dashboard-status
      "t" #'job-dashboard-tracker
      "c" #'job-dashboard-claude
      "o" #'job-dashboard-jobberwocky
      "g" #'job-dashboard-refresh)

(defun job-dashboard ()
  "Show the job hunt dashboard, and return its buffer."
  (interactive)
  (let ((buf (get-buffer-create job-dashboard-buffer-name)))
    (with-current-buffer buf
      (unless (derived-mode-p 'job-dashboard-mode) (job-dashboard-mode))
      (job-dashboard--render))
    (when (called-interactively-p 'any) (switch-to-buffer buf))
    buf))

(provide 'job-dashboard)
;;; job-dashboard.el ends here
