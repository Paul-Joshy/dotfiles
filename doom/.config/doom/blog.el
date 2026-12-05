;;; blog.el --- ~/blog: write Org, publish to paul-joshy.github.io -*- lexical-binding: t; -*-
;;
;;   ~/blog/posts/   published; folders become sections of the site
;;   ~/blog/posts/index.org  your home page; keep its #+INCLUDE line, which
;;                   pulls in posts-list.org (the generated list of posts)
;;   ~/blog/drafts/  private: never pushed or published
;;   ~/blog/static/  style.css and any shared images
;;   ~/blog/docs/    the built site that GitHub Pages serves (generated)
;;
;; Saving a post (anything in posts/) publishes the site.
;;
;; SPC n w  n new post · d new draft · m move this draft into posts
;;          v preview locally · p publish (build, commit, push)
;;          o open the live site · f find a blog file · w open the blog folder
;; Publishing also writes docs/rss.xml (the newest posts, in full).

(require 'ox-publish)

(defvar +blog-dir (expand-file-name "~/blog/"))
(defvar +blog-url "https://paul-joshy.github.io/")
(defvar +blog-title "Paul Joshy")

(defun +blog--path (&rest parts) (apply #'file-name-concat +blog-dir parts))

(defun +blog--preamble (_info)
  (format "<header class=\"site\"><a href=\"/\">%s</a><nav><span>❄ merry &amp; bright</span><a href=\"/rss.xml\">rss</a></nav></header>
<div class=\"lights\"></div>" +blog-title))

(defun +blog--postamble (info)
  (let* ((raw (car (plist-get info :date)))
         (date (if (eq (org-element-type raw) 'timestamp)
                   (format-time-string "%-d %B %Y" (org-timestamp-to-time raw))
                 (org-export-data (plist-get info :date) info))))
    (format "<footer class=\"site\">%s❄ written in Org, published from Emacs ☃</footer>"
            (if (string-empty-p date) "" (concat date " · ")))))

(defun +blog--drop-home (list)
  "LIST (an Org list as Lisp) without the line for the home page itself."
  (cons (car list)
        (delq nil (mapcar (lambda (item)
                            (unless (and (stringp (car item))
                                         (string-match-p "\\[\\[file:index\\.org\\]" (car item)))
                              (mapcar (lambda (x) (if (and (consp x) (memq (car x) '(unordered ordered)))
                                                      (+blog--drop-home x) x))
                                      item)))
                          (cdr list)))))

(defun +blog--ensure-list (_project)
  (let ((file (+blog--path "posts" "posts-list.org")))
    (unless (file-exists-p file) (with-temp-file file))))

(defun +blog--sitemap (_title list)
  "The post list alone; index.org includes it under your own writing."
  (org-list-to-org (+blog--drop-home list)))

(defun +blog--sitemap-entry (entry style project)
  "Home page line: date and linked title; folders show as section names."
  (if (and (eq style 'tree) (directory-name-p entry))
      (capitalize (replace-regexp-in-string "-" " " (file-name-nondirectory (directory-file-name entry))))
    (format "~%s~ [[file:%s][%s]]"                ; the date shows as <code>, styled in style.css
            (format-time-string "%-d %b %Y" (org-publish-find-date entry project))
            entry
            (org-publish-find-title entry project))))

(setq org-publish-project-alist
      `(("blog-posts"
         :base-directory ,(+blog--path "posts")
         :base-extension "org"
         :recursive t
         :publishing-directory ,(+blog--path "docs")
         :publishing-function org-html-publish-to-html
         :with-author nil :with-creator nil :with-toc nil :section-numbers nil
         :time-stamp-file nil
         :html-doctype "html5" :html-html5-fancy t
         :html-head-include-default-style nil :html-head-include-scripts nil
         :html-head "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">
<link rel=\"stylesheet\" href=\"/style.css\">
<link rel=\"alternate\" type=\"application/rss+xml\" title=\"Paul Joshy\" href=\"/rss.xml\">"
         :html-preamble +blog--preamble
         :html-postamble +blog--postamble
         :exclude "posts-list\\.org"         ; pulled into index.org, not a page of its own
         :preparation-function +blog--ensure-list   ; index.org's #+INCLUDE needs it to exist
         :auto-sitemap t
         :sitemap-filename "posts-list.org"
         :sitemap-function +blog--sitemap
         :sitemap-style tree
         :sitemap-sort-files anti-chronologically
         :sitemap-format-entry +blog--sitemap-entry)
        ("blog-post-files"              ; images etc. kept next to posts
         :base-directory ,(+blog--path "posts")
         :base-extension "png\\|jpe?g\\|gif\\|svg\\|webp\\|pdf"
         :recursive t
         :publishing-directory ,(+blog--path "docs")
         :publishing-function org-publish-attachment)
        ("blog-static"
         :base-directory ,(+blog--path "static")
         :base-extension "css\\|png\\|jpe?g\\|gif\\|svg\\|webp\\|ico"
         :recursive t
         :publishing-directory ,(+blog--path "docs")
         :publishing-function org-publish-attachment)
        ("blog" :components ("blog-posts" "blog-post-files" "blog-static"))))

(defun +blog--slug (title)
  (string-trim (replace-regexp-in-string "[^a-z0-9]+" "-" (downcase title)) "-" "-"))

(defun +blog--header (title)
  (format "#+title: %s\n#+date: %s\n\n" title (format-time-string "<%Y-%m-%d %a>")))

(defvar +blog--building nil "Non-nil while building, so its own saves don't publish.")

(defun +blog--build ()
  "Rebuild the whole site into docs/."
  (let ((+blog--building t))
    (save-some-buffers t (lambda () (and buffer-file-name (file-in-directory-p buffer-file-name +blog-dir))))
    (let ((org-html-htmlize-output-type 'css))   ; code blocks without the editor theme's colours
      (org-publish "blog" t)))
  ;; Org always publishes the list file as a page too; it only belongs inside index.html
  (let ((stray (+blog--path "docs" "posts-list.html")))
    (when (file-exists-p stray) (delete-file stray)))
  (+blog--write-rss)
  (with-temp-file (+blog--path "docs" ".nojekyll")))  ; serve files as they are

(defvar +blog-rss-items 20 "Posts in the feed, newest first.")

(defun +blog--post-files ()
  "Published posts (not the home page)."
  (seq-remove (lambda (f) (member (file-name-nondirectory f) '("index.org" "posts-list.org")))
              (org-publish-get-base-files (assoc "blog-posts" org-publish-project-alist))))

(defun +blog--post-html-body (file)
  "FILE's content as HTML, without the page around it."
  (with-temp-buffer
    (insert-file-contents file)
    (let ((default-directory (file-name-directory file))
          (org-html-htmlize-output-type 'css))
      (delay-mode-hooks (org-mode))
      (org-export-as 'html nil nil t '(:with-toc nil :section-numbers nil :with-title nil)))))

(defun +blog--write-rss ()
  "Write docs/rss.xml: the newest posts, in full."
  (let* ((project (assoc "blog-posts" org-publish-project-alist))
         (system-time-locale "C")
         (rfc822 (lambda (time) (format-time-string "%a, %d %b %Y %H:%M:%S +0000" time t)))
         (posts (seq-take
                 (seq-sort-by #'cdr (lambda (a b) (time-less-p b a))
                              (mapcar (lambda (f) (cons f (org-publish-find-date f project)))
                                      (+blog--post-files)))
                 +blog-rss-items)))
    (with-temp-file (+blog--path "docs" "rss.xml")
      (insert "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n"
              "<rss version=\"2.0\" xmlns:atom=\"http://www.w3.org/2005/Atom\">\n<channel>\n"
              (format "  <title>%s</title>\n  <link>%s</link>\n" (xml-escape-string +blog-title) +blog-url)
              (format "  <description>%s</description>\n" (xml-escape-string (concat "Writing by " +blog-title)))
              (format "  <atom:link href=\"%srss.xml\" rel=\"self\" type=\"application/rss+xml\"/>\n" +blog-url)
              "  <language>en</language>\n"
              (format "  <lastBuildDate>%s</lastBuildDate>\n" (funcall rfc822 nil)))
      (dolist (post posts)
        (let* ((file (car post))
               (url (concat +blog-url (file-name-sans-extension
                                       (file-relative-name file (+blog--path "posts")))
                            ".html"))
               (body (replace-regexp-in-string "]]>" "]]]]><![CDATA[>" (+blog--post-html-body file))))
          (insert "  <item>\n"
                  (format "    <title>%s</title>\n" (xml-escape-string (org-publish-find-title file project)))
                  (format "    <link>%s</link>\n    <guid isPermaLink=\"true\">%s</guid>\n" url url)
                  (format "    <pubDate>%s</pubDate>\n" (funcall rfc822 (cdr post)))
                  "    <description><![CDATA[" body "]]></description>\n"
                  "  </item>\n")))
      (insert "</channel>\n</rss>\n"))))

(defun +blog/new-post (title)
  "Start a post in posts/ (pick a folder for a section)."
  (interactive "sPost title: ")
  (let* ((dir (read-directory-name "Folder: " (+blog--path "posts/")))
         (file (expand-file-name (concat (+blog--slug title) ".org") dir)))
    (make-directory dir t)
    (find-file file)
    (when (zerop (buffer-size)) (insert (+blog--header title)))))

(defun +blog/new-draft (title)
  "Start a private draft in drafts/."
  (interactive "sDraft title: ")
  (find-file (+blog--path "drafts" (concat (+blog--slug title) ".org")))
  (when (zerop (buffer-size)) (insert (+blog--header title))))

(defun +blog/promote ()
  "Move this draft into posts/, adding a title and date if it has none."
  (interactive)
  (let ((src (buffer-file-name)))
    (unless (and src (file-in-directory-p src (+blog--path "drafts")))
      (user-error "This isn't a draft in %s" (+blog--path "drafts")))
    (let* ((dir (read-directory-name "Move into folder: " (+blog--path "posts/")))
           (dest (expand-file-name (file-name-nondirectory src) dir)))
      (when (file-exists-p dest) (user-error "%s already exists" dest))
      (save-excursion
        (goto-char (point-min))
        (let ((case-fold-search t) (head ""))
          (unless (save-excursion (re-search-forward "^#\\+title:" nil t))
            (setq head (format "#+title: %s\n"
                               (capitalize (replace-regexp-in-string "-" " " (file-name-base src))))))
          (unless (save-excursion (re-search-forward "^#\\+date:" nil t))
            (setq head (concat head (format "#+date: %s\n" (format-time-string "<%Y-%m-%d %a>")))))
          (unless (string-empty-p head) (insert head "\n"))))
      (save-buffer)
      (make-directory dir t)
      (rename-file src dest)
      (set-visited-file-name dest t t)
      (message "Moved to %s. SPC n w p publishes it." (abbreviate-file-name dest)))))

(defun +blog/preview ()
  "Build the site and open this post (or the home page) in the browser, without publishing."
  (interactive)
  (+blog--build)
  (let* ((file (buffer-file-name))
         (page (if (and file (file-in-directory-p file (+blog--path "posts")))
                   (+blog--path "docs" (concat (file-name-sans-extension
                                                (file-relative-name file (+blog--path "posts")))
                                               ".html"))
                 (+blog--path "docs" "index.html"))))
    (+blog--serve)
    (browse-url (concat "http://127.0.0.1:8711/"
                        (file-relative-name page (+blog--path "docs"))))))

(defvar +blog--server nil "Local preview server process.")
(defun +blog--serve ()
  "Serve docs/ on 127.0.0.1:8711, so absolute links like /style.css work."
  (unless (process-live-p +blog--server)
    (setq +blog--server
          (start-process "blog-preview" nil "python3" "-m" "http.server" "8711"
                         "--bind" "127.0.0.1" "--directory" (+blog--path "docs")))
    (set-process-query-on-exit-flag +blog--server nil)
    (sleep-for 0.5)))

(defvar +blog--publish-again nil "A save arrived while a push was running.")

(defun +blog/publish ()
  "Build the site, commit everything outside drafts/, and push. GitHub Pages
updates about a minute later."
  (interactive)
  (if (process-live-p (get-process "blog-publish"))
      (progn (setq +blog--publish-again t)
             (message "Blog: still pushing; will publish again when it finishes"))
    (+blog--publish-now)))

(defun +blog--publish-now ()
  (+blog--build)
  (let ((default-directory +blog-dir)
        (buf (get-buffer-create "*blog publish*")))
    (with-current-buffer buf (erase-buffer))
    (message "Blog built; pushing…")
    (make-process
     :name "blog-publish" :buffer buf
     :command '("sh" "-c" "git add -A && (git diff --cached --quiet || git commit -q -m \"Publish $(date '+%Y-%m-%d %H:%M')\") && git push -q -u origin main")
     :sentinel (lambda (proc _event)
                 (when (memq (process-status proc) '(exit signal))
                   (if (zerop (process-exit-status proc))
                       (message "Published: %s (live in about a minute)" +blog-url)
                     (message "Publishing failed; see *blog publish*")
                     (display-buffer (process-buffer proc)))
                   (when +blog--publish-again
                     (setq +blog--publish-again nil)
                     (+blog/publish)))))))

(defun +blog--publish-on-save-h ()
  "Saving a post or the home page publishes the site. Drafts don't."
  (when (and (not +blog--building)
             buffer-file-name
             (derived-mode-p 'org-mode)
             (file-in-directory-p buffer-file-name (+blog--path "posts"))
             (not (equal (file-name-nondirectory buffer-file-name) "posts-list.org")))
    (+blog/publish)))

(add-hook 'after-save-hook #'+blog--publish-on-save-h)

(defun +blog/open-site () (interactive) (browse-url +blog-url))
(defun +blog/find-file () (interactive) (let ((default-directory +blog-dir)) (call-interactively #'find-file)))
(defun +blog/open-folder () (interactive) (dired +blog-dir) (when (fboundp 'oil--enter) (oil--enter)))

(map! :leader
      (:prefix-map ("n w" . "writing (blog)")
       :desc "New post"            "n" #'+blog/new-post
       :desc "New draft"           "d" #'+blog/new-draft
       :desc "Move draft to posts" "m" #'+blog/promote
       :desc "Preview locally"     "v" #'+blog/preview
       :desc "Publish"             "p" #'+blog/publish
       :desc "Open live site"      "o" #'+blog/open-site
       :desc "Find blog file"      "f" #'+blog/find-file
       :desc "Open blog folder"    "w" #'+blog/open-folder))

(provide 'blog)
;;; blog.el ends here
