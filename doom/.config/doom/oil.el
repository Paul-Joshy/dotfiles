;;; oil.el --- edit directories as text, in the spirit of oil.nvim -*- lexical-binding: t; -*-
;;
;; Built on Dired and its editable mode, WDired. A directory opens as a list of
;; names you edit like any buffer, then save:
;;
;;   -      open this file's directory, cursor on the file; in a directory, go up
;;   RET    open the file or directory at point
;;   edit   change a name to rename it; type a path (sub/name) to move it
;;   dd     delete (marks the line; you confirm on save)
;;   o      new file; end the name with / for a directory
;;   (      show or hide the details (size, date, permissions)
;;   :w     apply the changes · C-c C-k discard them · q close
;;
;; Unlike oil.nvim, new files are created with `o' rather than by typing a new
;; line, because WDired only lets you edit existing names.

(require 'dired)
(require 'wdired)

(defun oil--editing-p () (eq major-mode 'wdired-mode))

(defun oil--dirty-p ()
  (and (oil--editing-p)
       (boundp 'wdired--old-content)
       (not (string= (buffer-string) wdired--old-content))))

(defun oil--enter ()
  "Make the current Dired buffer editable, with details hidden (even in a
buffer that was left showing them)."
  (when (memq major-mode '(dired-mode wdired-mode))
    (dired-hide-details-mode 1))
  (when (eq major-mode 'dired-mode)
    (wdired-change-to-wdired-mode)
    (when (bound-and-true-p evil-local-mode) (evil-normal-state))))

(defun oil--leave ()
  "Back to plain Dired; refuse if there are unsaved edits."
  (when (oil--editing-p)
    (when (oil--dirty-p)
      (user-error "Unsaved changes: :w applies them, C-c C-k discards them"))
    (wdired-change-to-dired-mode)))

(defun oil-open ()
  "Open the file or directory at point."
  (interactive)
  (oil--leave)
  (unwind-protect (dired-find-file) (oil--enter)))

(defun oil-up ()
  "Go to the parent directory."
  (interactive)
  (oil--leave)
  (unwind-protect (dired-up-directory) (oil--enter)))

(defun oil-jump ()
  "Open the current file's directory, or go up from a directory."
  (interactive)
  (if (memq major-mode '(dired-mode wdired-mode))
      (oil-up)
    (dired-jump)
    (oil--enter)))

(defun oil-save ()
  "Apply renames and moves, then delete what was marked, after confirming."
  (interactive)
  (when (oil--editing-p)
    (wdired-finish-edit)
    (dired-do-flagged-delete t)
    (oil--enter)))

(defun oil-discard ()
  "Throw away the edits."
  (interactive)
  (when (oil--editing-p)
    (wdired-abort-changes)
    (oil--enter)))

(defun oil--name-bounds ()
  "Start and end of the file name on this line, or nil."
  ;; Emacs 30's WDired marks up a line only when it is first edited.
  (wdired--before-change-fn (line-beginning-position) (line-end-position))
  (let* ((bol (line-beginning-position))
         (eol (line-end-position))
         (mark (next-single-property-change bol 'old-name nil eol)))
    (when (and mark (< mark eol) (get-text-property mark 'old-name))
      (let ((beg (1+ mark)))
        (cons beg (next-single-property-change beg 'end-name nil eol))))))

(defun oil--clear-names (beg end)
  "Clear the names on the lines from BEG to END, which marks them for deletion."
  (let ((end (copy-marker end)))        ; clearing names shrinks the buffer
    (save-excursion
      (goto-char beg)
      (while (and (< (point) end) (not (eobp)))
        (when-let ((bounds (oil--name-bounds)))
          (delete-region (car bounds) (cdr bounds)))
        (forward-line 1)))
    (set-marker end nil)))

(defun oil-create (name)
  "Create NAME here: a directory if it ends in /, otherwise an empty file."
  (interactive (list (read-string "New file (end with / for a directory): ")))
  (oil--leave)
  (let ((path (expand-file-name name (dired-current-directory))))
    (if (string-suffix-p "/" name)
        (make-directory path t)
      (make-empty-file path t))
    (revert-buffer)
    (dired-goto-file (directory-file-name path))
    (oil--enter)))

(defun oil-quit ()
  "Close the directory buffer."
  (interactive)
  (oil--leave)
  (quit-window))

;; dd on whole lines marks them for deletion instead of deleting text
(define-advice evil-delete (:around (fn beg end &optional type &rest args) oil)
  (if (and (oil--editing-p) (eq type 'line))
      (oil--clear-names beg end)
    (apply fn beg end type args)))

;; :w applies the edits
(define-advice evil-write (:around (fn &rest args) oil)
  (if (oil--editing-p) (oil-save) (apply fn args)))

(map! :n "-" #'oil-jump
      :map dired-mode-map
      :n "-"   #'oil-up
      :n "RET" #'oil-open
      :n "o"   #'oil-create
      :n "i"   #'oil--enter
      :map wdired-mode-map
      :n "("   #'dired-hide-details-mode   ; show or hide the details, as in plain Dired
      :n "-"   #'oil-up
      :n "RET" #'oil-open
      :n "o"   #'oil-create
      :n "q"   #'oil-quit
      "C-c C-c" #'oil-save
      "C-c C-k" #'oil-discard
      "C-x C-s" #'oil-save)

(provide 'oil)
;;; oil.el ends here
