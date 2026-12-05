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

(defun job-dashboard--render ()
  (let* ((inhibit-read-only t)
         (apps (job-dashboard--applications))
         (monday (job-dashboard--week-start))
         (this-week (seq-filter (lambda (a)
                                  (and (not (string< (job-dashboard--get a "date") monday))
                                       (not (equal (job-dashboard--get a "status") "drafted"))))
                                apps))
         (done (length this-week))
         (target job-dashboard-weekly-target)
         (statuses (seq-group-by (lambda (a) (job-dashboard--get a "status")) apps))
         (interviews (seq-filter (lambda (a) (equal (job-dashboard--get a "status") "interview")) apps))
         (latest (seq-take (seq-sort-by (lambda (a) (job-dashboard--get a "date")) #'string> apps) 6))
         (actions (job-dashboard--next-actions)))
    (erase-buffer)
    (insert "\n  " (propertize "Job hunt" 'face '(:inherit job-dashboard-heading :height 1.4))
            (propertize (format-time-string "   %A %-d %B") 'face 'job-dashboard-dim) "\n")
    (if (null apps)
        (insert "\n  No tracker found at " (job-dashboard--file "job_search_tracker.csv") "\n")
      (job-dashboard--heading (format "This week (from Mon %s)" monday))
      (let* ((cells 20) (filled (min cells (/ (* cells done) (max 1 target)))))
        (insert (format "    Applications  %2d / %d  " done target)
                (propertize (make-string filled ?█) 'face (if (>= done target) 'success 'warning))
                (propertize (make-string (- cells filled) ?░) 'face 'job-dashboard-dim) "\n"))
      (job-dashboard--heading (format "Pipeline (%d tracked)" (length apps)))
      (insert "    " (mapconcat (lambda (g) (format "%s %d" (car g) (length (cdr g))))
                                 (seq-sort-by (lambda (g) (- (length (cdr g)))) #'< statuses)
                                 " · ")
              "\n")
      (when interviews
        (job-dashboard--heading "Interviews")
        (mapc #'job-dashboard--app-line interviews))
      (job-dashboard--heading "Latest applications")
      (mapc #'job-dashboard--app-line latest))
    (when actions
      (job-dashboard--heading "Next actions (STATUS.md)")
      (dolist (item (seq-take actions 8))
        (insert "    ☐ " (job-dashboard--fit item) "\n"))
      (when (> (length actions) 8)
        (insert (propertize (format "    … %d more in STATUS.md\n" (- (length actions) 8))
                            'face 'job-dashboard-dim))))
    (insert "\n  " (propertize "RET open link · s STATUS.md · t tracker · c Claude · o jobberwocky · gr refresh"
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
