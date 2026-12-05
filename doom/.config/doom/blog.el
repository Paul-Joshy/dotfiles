;;; blog.el --- ~/blog: the whole accapaula.neocities.org site, written in Org -*- lexical-binding: t; -*-
;;
;;   ~/blog/site/    the website, as it appears at accapaula.neocities.org/
;;                   page.org          becomes /page.html
;;                   folder/index.org  becomes /folder/ (any depth, any layout)
;;                   anything else (images, css, hand-written .html pages with
;;                   scripts, ...) is published exactly as it is
;;   ~/blog/site/posts/  the blog: dated posts, a generated list, an RSS feed,
;;                   older/newer links. posts/index.org is its home page (keep
;;                   its #+INCLUDE line, which adds the generated list)
;;   ~/blog/drafts/  private: never pushed or published
;;   ~/blog/docs/    the built site, uploaded to Neocities (generated)
;;
;; Saving any Org file in site/ publishes: build, commit, upload what changed
;; to Neocities (neocities-sync.rb), back the repo up to a private GitHub repo.
;;
;; SPC n w  n new post · N new page · d new draft · m move this draft into posts
;;          v preview locally · p publish · o open the live site
;;          f find a site file · w open the site folder
;;
;; Every page has a default frame; change any part from the page itself:
;;
;;   #+title: …          the heading on the page
;;   #+tab: …            the browser tab text, when it should differ
;;   #+back: Thanks for reading! Tap here to go [[/][back home]].
;;                       the closing line. With a link in it, it's used as
;;                       written; without one, the whole line links to
;;                       #+back_url. "none" hides it.
;;   #+back_url: /       where a plain #+back line points
;;   #+nav: none | show  links at the top (posts show them, pages don't)
;;   #+redirect_from: /old.html   old addresses that should land here
;;   posts only:
;;   #+date: <2026-12-05 Sat>
;;   #+older: … / #+newer: …      your own older/newer link, or "none"
;;   #+unlisted: t       published, but not in the post list or the feed
;;
;; Links that start with / point at the site root: [[/][home]], [[/posts/][the blog]].

(require 'ox-publish)
(require 'xml)   ; xml-escape-string

(defvar +blog-dir (expand-file-name "~/blog/"))
(defvar +blog-url "https://accapaula.neocities.org/posts/" "The blog's address (for the feed).")
(defvar +blog-site-url "https://accapaula.neocities.org/")
(defvar +blog-sync-script (expand-file-name "neocities-sync.rb" (file-name-directory (or load-file-name buffer-file-name))))
(defvar +blog-title "Paul's personal blog")

(defun +blog--path (&rest parts) (apply #'file-name-concat +blog-dir parts))
(defun +blog--site (&rest parts) (apply #'file-name-concat +blog-dir "site" parts))
(defun +blog--posts (&rest parts) (apply #'file-name-concat +blog-dir "site" "posts" parts))

(defvar +blog-photos-album nil
  "Name of the Immich album shown on the Photos page, or nil for no Photos page.")

;;; Page frame

(defvar +blog-default-back "← all posts" "Closing line of a post, unless it sets #+back.")
(defvar +blog-default-back-url "/posts/")
(defvar +blog-home-back "Take me home" "Closing line of the blog's home page.")
(defvar +blog-page-back "← home" "Closing line of other pages.")

(org-export-define-derived-backend 'blog-html 'html
  :options-alist '((:back "BACK" nil nil parse)
                   (:back-url "BACK_URL" nil nil t)
                   (:older "OLDER" nil nil parse)
                   (:newer "NEWER" nil nil parse)
                   (:nav "NAV" nil nil t)
                   (:tab "TAB" nil nil t)
                   (:unlisted "UNLISTED" nil nil t)
                   (:redirect-from "REDIRECT_FROM" nil nil space))
  :translate-alist '((template . +blog--template)
                     (headline . +blog--headline)
                     (section . +blog--section)
                     (paragraph . +blog--paragraph))
  :filters-alist '((:filter-final-output . +blog--tidy-html)))

(defun +blog--publish-to-html (plist filename pub-dir)
  (org-publish-org-to 'blog-html filename ".html" plist pub-dir))

(defun +blog--headline (headline contents info)
  "A plain <h2>/<h3>…, with an id made from its words (or its CUSTOM_ID)."
  (let* ((level (min 6 (1+ (org-export-get-relative-level headline info))))
         (title (org-export-data (org-element-property :title headline) info))
         (id (or (org-element-property :CUSTOM_ID headline)
                 (+blog--slug (org-element-interpret-data (org-element-property :title headline))))))
    (format "<h%d id=\"%s\">%s</h%d>\n%s" level id title level (or contents ""))))

(defun +blog--section (_section contents _info) (or contents ""))

(defun +blog--paragraph (paragraph contents info)
  (let ((html (org-html-paragraph paragraph contents info)))
    (replace-regexp-in-string "<p>\n" "<p>" (replace-regexp-in-string "\n</p>" "</p>" html))))

(defun +blog--label-tables (html)
  "Give each table cell a data-label from its column heading, which the
scrapbook's style.css shows on phones."
  (with-temp-buffer
    (insert html)
    (goto-char (point-min))
    (while (re-search-forward "<table[^>]*>" nil t)
      (let* ((start (point))
             (end (save-excursion (re-search-forward "</table>" nil t)))
             (heads (save-excursion
                      (let (hs)
                        (while (re-search-forward "<th[^>]*>\\(\\(?:.\\|\n\\)*?\\)</th>" end t)
                          (push (string-trim (replace-regexp-in-string "<[^>]+>" "" (match-string 1))) hs))
                        (nreverse hs)))))
        (when heads
          (while (re-search-forward "<tr[^>]*>" end t)
            (let ((row-end (save-excursion (re-search-forward "</tr>" end t))) (col 0))
              (while (re-search-forward "<td\\([^>]*\\)>" row-end t)
                (unless (string-match-p "data-label" (match-string 1))
                  (replace-match (format "<td%s data-label=\"%s\">" (match-string 1)
                                         (xml-escape-string (or (nth col heads) "")))
                                 t t)
                  (setq end (save-excursion (re-search-forward "</table>" nil t))
                        row-end (save-excursion (re-search-forward "</tr>" end t))))
                (setq col (1+ col))))))
        (goto-char start)
        (re-search-forward "</table>" nil t)))
    (buffer-string)))

(defun +blog--tidy-html (html _backend _info)
  "Root links, labelled tables, and none of Org's generated ids, classes and
figure numbers."
  (let ((rules '(("\\(href\\|src\\)=\"file:///" . "\\1=\"/")          ; [[/][home]] means the site root
                 (" id=\"org[0-9a-f]+\"" . "")
                 (" class=\"org-\\(ul\\|ol\\|dl\\|left\\|right\\|center\\)\"" . "")
                 ("<colgroup>\\(?:.\\|\n\\)*?</colgroup>\n?" . "")
                 ("<span class=\"figure-number\">[^<]*</span>" . "")
                 ("\n\\{3,\\}" . "\n\n"))))
    (dolist (r rules)
      (setq html (replace-regexp-in-string (car r) (cdr r) html)))
    (+blog--label-tables html)))

(defun +blog--keyword (info prop)
  "PROP as typed on the page, trimmed, or nil."
  (let ((v (plist-get info prop)))
    (when v
      (let ((s (string-trim (if (stringp v) v (org-element-interpret-data v)))))
        (unless (string-empty-p s) s)))))

(defun +blog--kind (file)
  "What FILE is: `post', `blog-home', `site-home' or `page'."
  (let ((name (file-name-nondirectory file)))
    (cond ((file-in-directory-p file (+blog--posts))
           (if (and (equal name "index.org") (equal (file-name-directory file) (file-name-as-directory (+blog--posts))))
               'blog-home 'post))
          ((equal (expand-file-name file) (expand-file-name (+blog--site "index.org"))) 'site-home)
          (t 'page))))

(defun +blog--head (kind)
  (concat "<meta charset=\"utf-8\">\n"
          "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
          "<link rel=\"stylesheet\" href=\"/style.css\">\n"
          "<link rel=\"stylesheet\" href=\"/site.css\">\n"
          "<link rel=\"stylesheet\" href=\"/season.css\">\n"
          (if (memq kind '(post blog-home))
              (format "<link rel=\"alternate\" type=\"application/rss+xml\" title=\"%s\" href=\"/posts/rss.xml\">\n"
                      (xml-escape-string +blog-title))
            "")))

(defun +blog--listed-posts ()
  "Listed posts, newest first."
  (let ((project (assoc "blog-posts" org-publish-project-alist)))
    (seq-sort-by (lambda (f) (org-publish-find-date f project))
                 (lambda (a b) (time-less-p b a))
                 (+blog--post-files))))

(defun +blog--neighbour-link (file target arrow-first)
  (let* ((project (assoc "blog-posts" org-publish-project-alist))
         (href (file-relative-name (concat (file-name-sans-extension target) ".html")
                                   (file-name-directory file)))
         (title (xml-escape-string (org-publish-find-title target project))))
    (format "<a href=\"%s\">%s</a>" href (if arrow-first (concat "← " title) (concat title " →")))))

(defun +blog--older-newer (file info)
  (let* ((posts (+blog--listed-posts))
         (tail (member file posts))
         (older (and tail (cadr tail)))
         (newer (and tail (car (last (seq-take-while (lambda (f) (not (equal f file))) posts)))))
         (part (lambda (prop default-target arrow-first class)
                 (let ((typed (+blog--keyword info prop)))
                   (cond ((equal typed "none") nil)
                         (typed (format "<span class=\"%s\">%s</span>" class (org-export-data (plist-get info prop) info)))
                         (default-target (format "<span class=\"%s\">%s</span>" class
                                                 (+blog--neighbour-link file default-target arrow-first)))))))
         (o (funcall part :older older t "older"))
         (n (funcall part :newer newer nil "newer")))
    (when (or o n)
      (format "<nav class=\"older-newer\">%s%s</nav>\n" (or o "") (or n "")))))

(defun +blog--back-line (info kind)
  (let* ((typed (+blog--keyword info :back))
         (default-text (pcase kind ('post +blog-default-back) ('blog-home +blog-home-back) (_ +blog-page-back)))
         (url (or (+blog--keyword info :back-url) (if (eq kind 'post) +blog-default-back-url "/"))))
    (cond ((equal typed "none") nil)
          ((and (null typed) (eq kind 'site-home)) nil)       ; the home page has nowhere to go back to
          ((and typed (string-match-p "\\[\\[" typed))
           (format "<p class=\"back\">%s</p>\n" (org-export-data (plist-get info :back) info)))
          (t (format "<p class=\"back\"><a href=\"%s\">%s</a></p>\n" url
                     (if typed (org-export-data (plist-get info :back) info)
                       (xml-escape-string default-text)))))))

(defun +blog--nav (info &optional kind)
  (let ((typed (+blog--keyword info :nav)))
    (when (if typed (not (equal typed "none")) (memq kind '(post blog-home)))
      (format "<nav class=\"crumbs\"><a href=\"/\">home</a> · <a href=\"/posts/\">posts</a>%s · <a href=\"/posts/rss.xml\">rss</a></nav>\n"
              (if (and (+blog--photos-enabled-p) (file-exists-p (+blog--path "docs" "posts" "photos.html")))
                  " · <a href=\"/posts/photos.html\">photos</a>" "")))))

(defun +blog--template (contents info)
  (let* ((file (plist-get info :input-file))
         (kind (+blog--kind file))
         (unlisted (equal (+blog--keyword info :unlisted) "t"))
         (title (org-export-data (plist-get info :title) info))
         (title-text (replace-regexp-in-string "<[^>]+>" "" title))
         (tab (or (+blog--keyword info :tab)
                  (if (eq kind 'post) (concat title-text " · " +blog-title) title-text)))
         (raw-date (car (plist-get info :date)))
         (date (and (eq (org-element-type raw-date) 'timestamp)
                    (format-time-string "%-d %B %Y" (org-timestamp-to-time raw-date)))))
    (concat
     "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n" (+blog--head kind)
     (format "<title>%s</title>\n" (xml-escape-string (replace-regexp-in-string "&[a-z]+;" "'" tab)))
     "</head>\n<body>\n"
     (or (+blog--nav info kind) "")
     (format "<main>\n<article%s>\n<h1>%s</h1>\n" (if (eq kind 'blog-home) " class=\"home\"" "") title)
     contents
     (or (org-html-footnote-section info) "")
     "</article>\n</main>\n<footer class=\"site\">\n"
     (if (and (eq kind 'post) (not unlisted)) (or (+blog--older-newer file info) "") "")
     (or (+blog--back-line info kind) "")
     (if date (format "<p class=\"date\">%s</p>\n" date) "")
     "</footer>\n</body>\n</html>\n")))

;;; The blog's post list

(defun +blog--unlisted-p (file)
  "Non-nil if FILE has `#+unlisted: t'."
  (with-temp-buffer
    (insert-file-contents file nil 0 4000)
    (let ((case-fold-search t))
      (re-search-forward "^#\\+unlisted:[ \t]*\\(t\\|yes\\)[ \t]*$" nil t))))

(defun +blog--drop-home (list)
  "LIST (an Org list as Lisp) without the blog's home page or unlisted posts."
  (cons (car list)
        (delq nil (mapcar (lambda (item)
                            (unless (and (stringp (car item))
                                         (string-match "\\[\\[file:\\([^]]+\\.org\\)\\]" (car item))
                                         (let ((f (match-string 1 (car item))))
                                           (or (equal f "index.org")
                                               (+blog--unlisted-p (+blog--posts f)))))
                              (mapcar (lambda (x) (if (and (consp x) (memq (car x) '(unordered ordered)))
                                                      (+blog--drop-home x) x))
                                      item)))
                          (cdr list)))))

(defun +blog--ensure-list (_project)
  (let ((file (+blog--posts "posts-list.org")))
    (unless (file-exists-p file) (with-temp-file file))))

(defun +blog--sitemap (_title list)
  "The post list alone; posts/index.org includes it under your own writing."
  (org-list-to-org (+blog--drop-home list)))

(defun +blog--sitemap-entry (entry style project)
  "Home page line: date and linked title; folders show as section names."
  (if (and (eq style 'tree) (directory-name-p entry))
      (capitalize (replace-regexp-in-string "-" " " (file-name-nondirectory (directory-file-name entry))))
    (format "~%s~ [[file:%s][%s]]"                ; the date shows as <code>, styled in site.css
            (format-time-string "%-d %b %Y" (org-publish-find-date entry project))
            entry
            (org-publish-find-title entry project))))

;;; Projects

(setq org-publish-project-alist
      `(("site-pages"                   ; every Org page outside the blog
         :base-directory ,(+blog--site)
         :base-extension "org"
         :recursive t
         :exclude "\\`posts/"
         :publishing-directory ,(+blog--path "docs")
         :publishing-function +blog--publish-to-html
         :with-author nil :with-creator nil :with-toc nil :section-numbers nil
         :time-stamp-file nil :html-table-attributes nil
         :with-special-strings nil          ; -- and ... stay as typed
         :html-doctype "html5" :html-html5-fancy t)
        ("blog-posts"
         :base-directory ,(+blog--posts)
         :base-extension "org"
         :recursive t
         :publishing-directory ,(+blog--path "docs" "posts")
         :publishing-function +blog--publish-to-html
         :with-author nil :with-creator nil :with-toc nil :section-numbers nil
         :time-stamp-file nil :html-table-attributes nil
         :with-special-strings nil          ; -- and ... stay as typed
         :html-doctype "html5" :html-html5-fancy t
         :exclude "posts-list\\.org"         ; pulled into index.org, not a page of its own
         :preparation-function +blog--ensure-list   ; index.org's #+INCLUDE needs it to exist
         :auto-sitemap t
         :sitemap-filename "posts-list.org"
         :sitemap-function +blog--sitemap
         :sitemap-style tree
         :sitemap-sort-files anti-chronologically
         :sitemap-format-entry +blog--sitemap-entry)
        ("site-files"                   ; everything that isn't Org, copied as it is
         :base-directory ,(+blog--site)
         :base-extension any
         :recursive t
         :exclude "\\.org\\'\\|\\.DS_Store\\'\\|~\\'\\|\\`#\\|/#"
         :publishing-directory ,(+blog--path "docs")
         :publishing-function org-publish-attachment)
        ("site" :components ("site-pages" "blog-posts" "site-files"))))

;;; Building

(defun +blog--slug (title)
  (string-trim (replace-regexp-in-string "[^a-z0-9]+" "-" (downcase title)) "-" "-"))

(defun +blog--header (title &optional post)
  (concat (format "#+title: %s\n" title)
          (if post (format "#+date: %s\n" (format-time-string "<%Y-%m-%d %a>")) "")
          "# Optional (remove the leading \"# \" to use; see blog.el for all of them):\n"
          "# #+back: Thanks for reading! Tap here to go [[/][back home]].\n"
          (if post "# #+older: none\n# #+unlisted: t\n" "# #+nav: show\n# #+tab: Text for the browser tab\n")
          "\n"))

(defun +blog--write-redirects ()
  "For each `#+redirect_from: /old.html' in site/, write a small page at the old
address that sends visitors to the page that replaced it."
  (dolist (file (directory-files-recursively (+blog--site) "\\.org\\'"))
    (with-temp-buffer
      (insert-file-contents file nil 0 4000)
      (goto-char (point-min))
      (let ((case-fold-search t)
            (target (concat "/" (file-name-sans-extension (file-relative-name file (+blog--site))) ".html")))
        (while (re-search-forward "^#\\+redirect_from:[ \t]*\\(.+\\)$" nil t)
          (dolist (old (split-string (match-string 1)))
            (let ((out (+blog--path "docs" (string-remove-prefix "/" old))))
              (make-directory (file-name-directory out) t)
              (with-temp-file out
                (insert (format "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n<title>Moved</title>\n<link rel=\"canonical\" href=\"%s\">\n<meta http-equiv=\"refresh\" content=\"0; url=%s\">\n</head>\n<body>\n<p>This page moved to <a href=\"%s\">%s</a>.</p>\n</body>\n</html>\n"
                                target target target target))))))))))

(defvar +blog--building nil "Non-nil while building, so its own saves don't publish.")

(defun +blog--build ()
  "Rebuild the whole site into docs/."
  (+blog--build-photos)
  (let ((+blog--building t))
    (save-some-buffers t (lambda () (and buffer-file-name (file-in-directory-p buffer-file-name +blog-dir))))
    (let ((org-html-htmlize-output-type 'css))   ; code blocks without the editor theme's colours
      (org-publish "site" t)))
  ;; Org always publishes the list file as a page too; it only belongs inside index.html
  (let ((stray (+blog--path "docs" "posts" "posts-list.html")))
    (when (file-exists-p stray) (delete-file stray)))
  (+blog--write-redirects)
  (+blog--write-rss))

;;; Feed

(defvar +blog-rss-items 20 "Posts in the feed, newest first.")

(defun +blog--post-files ()
  "Posts for the feed and older/newer links (not the blog home, not unlisted ones)."
  (seq-remove (lambda (f) (or (member (file-name-nondirectory f) '("index.org" "posts-list.org"))
                              (+blog--unlisted-p f)))
              (org-publish-get-base-files (assoc "blog-posts" org-publish-project-alist))))

(defun +blog--post-html-body (file)
  "FILE's content as HTML, without the page around it."
  (with-temp-buffer
    (insert-file-contents file)
    (let ((default-directory (file-name-directory file))
          (org-html-htmlize-output-type 'css))
      (delay-mode-hooks (org-mode))
      (org-export-as 'blog-html nil nil t '(:with-toc nil :section-numbers nil :with-title nil
                                           :html-doctype "html5" :html-html5-fancy t :html-table-attributes nil)))))

(defun +blog--xml-safe (text)
  "TEXT without control characters, which XML forbids (a stray C-q is enough)."
  (replace-regexp-in-string (rx (any (0 . 8) 11 12 (14 . 31))) "" text))

(defun +blog--write-rss ()
  "Write docs/posts/rss.xml: the newest posts, in full."
  (let* ((project (assoc "blog-posts" org-publish-project-alist))
         (system-time-locale "C")
         (rfc822 (lambda (time) (format-time-string "%a, %d %b %Y %H:%M:%S +0000" time t)))
         (posts (seq-take (+blog--listed-posts) +blog-rss-items)))
    (with-temp-file (+blog--path "docs" "posts" "rss.xml")
      (insert "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n"
              "<rss version=\"2.0\" xmlns:atom=\"http://www.w3.org/2005/Atom\">\n<channel>\n"
              (format "  <title>%s</title>\n  <link>%s</link>\n" (xml-escape-string +blog-title) +blog-url)
              (format "  <description>%s</description>\n" (xml-escape-string +blog-title))
              (format "  <atom:link href=\"%srss.xml\" rel=\"self\" type=\"application/rss+xml\"/>\n" +blog-url)
              "  <language>en</language>\n"
              (format "  <lastBuildDate>%s</lastBuildDate>\n" (funcall rfc822 nil)))
      (dolist (file posts)
        (let* ((url (concat +blog-url (file-name-sans-extension (file-relative-name file (+blog--posts))) ".html"))
               (body (replace-regexp-in-string "]]>" "]]]]><![CDATA[>"
                                               (+blog--xml-safe (+blog--post-html-body file)))))
          (insert "  <item>\n"
                  (format "    <title>%s</title>\n" (xml-escape-string (+blog--xml-safe (org-publish-find-title file project))))
                  (format "    <link>%s</link>\n    <guid isPermaLink=\"true\">%s</guid>\n" url url)
                  (format "    <pubDate>%s</pubDate>\n" (funcall rfc822 (org-publish-find-date file project)))
                  "    <description><![CDATA[" body "]]></description>\n"
                  "  </item>\n")))
      (insert "</channel>\n</rss>\n"))))

;;; Commands

(defun +blog/new-post (title)
  "Start a blog post (pick a folder under posts/ for a section)."
  (interactive "sPost title: ")
  (let* ((dir (read-directory-name "Folder: " (file-name-as-directory (+blog--posts))))
         (file (expand-file-name (concat (+blog--slug title) ".org") dir)))
    (make-directory dir t)
    (find-file file)
    (when (zerop (buffer-size)) (insert (+blog--header title t)))))

(defun +blog/new-page (path title)
  "Start a page anywhere on the site. PATH is where it lives, e.g. \"notes/recipes\"
(becomes /notes/recipes.html) or \"notes/recipes/\" (a folder, /notes/recipes/)."
  (interactive (list (read-string "Page path under the site (e.g. notes/recipes, or notes/recipes/ for a folder): ")
                     (read-string "Title: ")))
  (let* ((rel (string-remove-prefix "/" path))
         (file (+blog--site (if (string-suffix-p "/" rel) (concat rel "index.org") (concat rel ".org")))))
    (make-directory (file-name-directory file) t)
    (find-file file)
    (when (zerop (buffer-size)) (insert (+blog--header title)))))

(defun +blog/new-draft (title)
  "Start a private draft in drafts/."
  (interactive "sDraft title: ")
  (find-file (+blog--path "drafts" (concat (+blog--slug title) ".org")))
  (when (zerop (buffer-size)) (insert (+blog--header title t))))

(defun +blog/promote ()
  "Move this draft into the blog, adding a title and date if it has none."
  (interactive)
  (let ((src (buffer-file-name)))
    (unless (and src (file-in-directory-p src (+blog--path "drafts")))
      (user-error "This isn't a draft in %s" (+blog--path "drafts")))
    (let* ((dir (read-directory-name "Move into folder: " (file-name-as-directory (+blog--posts))))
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
      (message "Moved to %s. Saving it again publishes it." (abbreviate-file-name dest)))))

(defvar +blog--server nil "Local preview server process.")

(defun +blog--serve ()
  "Serve docs/ on 127.0.0.1:8711, laid out exactly like the live site."
  (unless (process-live-p +blog--server)
    (setq +blog--server
          (start-process "blog-preview" nil "python3" "-m" "http.server" "8711"
                         "--bind" "127.0.0.1" "--directory" (+blog--path "docs")))
    (set-process-query-on-exit-flag +blog--server nil)
    (sleep-for 0.5)))

(defun +blog/preview ()
  "Build the site and open this page (or the home page) in the browser, without publishing."
  (interactive)
  (+blog--build)
  (+blog--serve)
  (let ((file (buffer-file-name)))
    (browse-url (concat "http://127.0.0.1:8711/"
                        (if (and file (file-in-directory-p file (+blog--site)) (string-suffix-p ".org" file))
                            (concat (file-name-sans-extension (file-relative-name file (+blog--site))) ".html")
                          "")))))

(defvar +blog--publish-again nil "A save arrived while a push was running.")

(defun +blog/publish ()
  "Build the site, commit, upload what changed to Neocities, back up to GitHub."
  (interactive)
  (if (process-live-p (get-process "blog-publish"))
      (progn (setq +blog--publish-again t)
             (message "Site: still uploading; will publish again when it finishes"))
    (+blog--publish-now)))

(defun +blog--publish-now ()
  (+blog--build)
  (let ((default-directory +blog-dir)
        (buf (get-buffer-create "*blog publish*")))
    (with-current-buffer buf (erase-buffer))
    (message "Site built; uploading to Neocities…")
    (make-process
     :name "blog-publish" :buffer buf
     ;; commit, upload the site, then back up the repo; stop at the first failure
     :command (list "sh" "-c"
                    (concat "git add -A && (git diff --cached --quiet || git commit -q -m \"Publish $(date '+%Y-%m-%d %H:%M')\")"
                            " && " (shell-quote-argument +blog-sync-script) " docs --root"
                            " && echo '[backup]' && git push -q origin main"))
     :sentinel (lambda (proc _event)
                 (when (memq (process-status proc) '(exit signal))
                   (cond ((zerop (process-exit-status proc))
                          (message "Published: %s" +blog-site-url))
                         ((with-current-buffer (process-buffer proc)
                            (save-excursion (goto-char (point-min)) (search-forward "[backup]" nil t)))
                          (message "Published to %s, but the GitHub backup push failed; see *blog publish*" +blog-site-url))
                         (t (message "Publishing failed; see *blog publish*")
                            (display-buffer (process-buffer proc))))
                   (when +blog--publish-again
                     (setq +blog--publish-again nil)
                     (+blog/publish)))))))

(defun +blog--publish-on-save-h ()
  "Saving any Org file in site/ publishes. Drafts don't."
  (when (and (not +blog--building)
             buffer-file-name
             (derived-mode-p 'org-mode)
             (file-in-directory-p buffer-file-name (+blog--site))
             (not (equal (file-name-nondirectory buffer-file-name) "posts-list.org")))
    (+blog/publish)))

(add-hook 'after-save-hook #'+blog--publish-on-save-h)

(defun +blog/open-site () (interactive) (browse-url +blog-site-url))
(defun +blog/find-file () (interactive) (let ((default-directory (file-name-as-directory (+blog--site)))) (call-interactively #'find-file)))
(defun +blog/open-folder () (interactive) (dired (+blog--site)) (when (fboundp 'oil--enter) (oil--enter)))

(map! :leader
      (:prefix-map ("n w" . "website")
       :desc "New blog post"       "n" #'+blog/new-post
       :desc "New page"            "N" #'+blog/new-page
       :desc "New draft"           "d" #'+blog/new-draft
       :desc "Move draft to posts" "m" #'+blog/promote
       :desc "Preview locally"     "v" #'+blog/preview
       :desc "Publish"             "p" #'+blog/publish
       :desc "Open live site"      "o" #'+blog/open-site
       :desc "Find site file"      "f" #'+blog/find-file
       :desc "Open site folder"    "w" #'+blog/open-folder))

;;; Photos page, from an Immich album, with the photos on Cloudflare R2
;;
;; Publishing downloads the album's photos at web size (Immich's own copies,
;; which carry no location or camera data) into a cache outside the blog repo,
;; mirrors that cache to an R2 bucket with rclone, and writes docs/photos.html
;; with images loading from the bucket. Photos never go into git. A photo taken
;; out of the album is deleted from the bucket on the next publish.
;;
;; The Immich address and API key come from imtui's config at build time and
;; are never written anywhere. If Immich or R2 can't be reached, the last
;; Photos page is kept as it is.

(defvar +blog-immich-config (expand-file-name "~/.config/imtui/config.toml"))
(defvar +blog-photos-cache (expand-file-name "~/.cache/blog-photos/")
  "Local copy of the photos, mirrored to `+blog-photos-remote'.")
(defvar +blog-photos-remote "r2:blog-photos/photos"
  "rclone destination for the photos.")
(defvar +blog-photos-base-url nil
  "Public URL of `+blog-photos-remote', e.g. \"https://pub-xxxx.r2.dev/photos\".
The Photos page is built only when this and `+blog-photos-album' are set.")

(defun +blog--photos-enabled-p () (and +blog-photos-album +blog-photos-base-url t))

(defun +blog--immich-setting (name)
  (with-temp-buffer
    (insert-file-contents +blog-immich-config)
    (when (re-search-forward (format "^%s[ \t]*=[ \t]*\"\\([^\"]+\\)\"" name) nil t)
      (match-string 1))))

(defun +blog--immich-request (path &optional body binary)
  "Call Immich at PATH (POSTing BODY as JSON when given).
Return parsed JSON, or (BYTES . CONTENT-TYPE) when BINARY."
  (let* ((url-request-method (if body "POST" "GET"))
         (url-request-data (and body (encode-coding-string (json-encode body) 'utf-8)))
         (url-request-extra-headers
          `(("x-api-key" . ,(+blog--immich-setting "api_key"))
            ("Accept" . ,(if binary "*/*" "application/json"))
            ,@(and body '(("Content-Type" . "application/json")))))
         (url-show-status nil)
         (buf (condition-case nil
                  (url-retrieve-synchronously
                   (concat (string-remove-suffix "/" (+blog--immich-setting "server_url")) path)
                   t t 30)
                (error nil))))
    (unless buf (error "Immich isn't reachable; is it running?"))
    (with-current-buffer buf
      (unwind-protect
          (progn
            (goto-char (point-min))
            (cond ((not (looking-at "HTTP/")) (error "Immich isn't reachable; is it running?"))
                  ((not (looking-at "HTTP/[0-9.]+ 2"))
                   (error "Immich answered %s" (buffer-substring (point) (line-end-position)))))
            (let ((type (save-excursion
                          (when (re-search-forward "^Content-Type: *\\([^;\r\n]+\\)" nil t)
                            (downcase (match-string 1))))))
              (re-search-forward "\r?\n\r?\n")
              (if binary
                  (cons (buffer-substring-no-properties (point) (point-max)) type)
                (set-buffer-multibyte t)
                (decode-coding-region (point) (point-max) 'utf-8)
                (json-parse-buffer :object-type 'alist :array-type 'list :null-object nil))))
        (kill-buffer buf)))))

(defun +blog--immich-album ()
  "The album named `+blog-photos-album' (any letter case)."
  (or (seq-find (lambda (a) (string= (downcase (alist-get 'albumName a)) (downcase +blog-photos-album)))
                (+blog--immich-request "/api/albums"))
      (error "No Immich album named %S" +blog-photos-album)))

(defun +blog--immich-album-photos (album-id)
  "Photos in ALBUM-ID, newest first (Immich 3 lists them through search)."
  (let ((page 1) photos)
    (while page
      (let* ((res (alist-get 'assets (+blog--immich-request
                                      "/api/search/metadata"
                                      `((albumIds . [,album-id]) (type . "IMAGE") (withExif . t)
                                        (size . 250) (page . ,page) (order . "desc"))))))
        (setq photos (append photos (alist-get 'items res))
              page (let ((next (alist-get 'nextPage res))) (and next (string-to-number next))))))
    photos))

(defun +blog--save-bytes (bytes file)
  (let ((coding-system-for-write 'no-conversion))
    (with-temp-file file
      (set-buffer-multibyte nil)
      (insert bytes))))

(defun +blog--photo-file (id size)
  "The cached file for photo ID at SIZE, if it has been downloaded."
  (car (file-expand-wildcards (expand-file-name (format "%s-%s.*" id size) +blog-photos-cache))))

(defun +blog--download-photos (photos)
  "Bring the cache in line with PHOTOS. Return non-nil if anything changed."
  (make-directory +blog-photos-cache t)
  (let (keep changed)
    (dolist (p photos)
      (let ((id (alist-get 'id p)))
        (dolist (size '("thumbnail" "preview"))
          (let ((file (+blog--photo-file id size)))
            (unless file
              (let* ((got (+blog--immich-request (format "/api/assets/%s/thumbnail?size=%s" id size) nil t))
                     (ext (if (equal (cdr got) "image/webp") "webp" "jpg")))
                (setq file (expand-file-name (format "%s-%s.%s" id size ext) +blog-photos-cache)
                      changed t)
                (+blog--save-bytes (car got) file)))
            (push file keep)))))
    (dolist (f (directory-files +blog-photos-cache t "\\.\\(jpg\\|webp\\)\\'"))
      (unless (member f keep) (delete-file f) (setq changed t)))
    changed))

(defun +blog--upload-photos ()
  "Mirror the cache to R2. Signals an error if rclone fails."
  (with-temp-buffer
    (unless (zerop (call-process "rclone" nil t nil "sync" "--fast-list" +blog-photos-cache +blog-photos-remote))
      (error "rclone: %s" (string-trim (buffer-string))))))

(defun +blog--build-photos ()
  "Refresh the photos on R2 and docs/photos.html from the Immich album."
  (when (+blog--photos-enabled-p)
    (condition-case err
        (let* ((album (+blog--immich-album))
               (photos (+blog--immich-album-photos (alist-get 'id album))))
          (+blog--download-photos photos)
          (+blog--upload-photos)
          (+blog--write-photos-page album photos)
          (message "Photos: %d from Immich album %S" (length photos) (alist-get 'albumName album)))
      (error (message "Photos not refreshed (%s); keeping the last Photos page"
                      (error-message-string err))))))

(defun +blog--write-photos-page (album photos)
  (let ((base (string-remove-suffix "/" +blog-photos-base-url))
        (page (+blog--path "docs" "posts" "photos.html")))
    (unless (file-exists-p page) (write-region "" nil page))   ; so its own header shows the tab
    (with-temp-file page
      (insert "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n" (+blog--head 'post)
              (format "<title>Photos · %s</title>\n" (xml-escape-string +blog-title))
              "</head>\n<body>\n" (+blog--nav nil 'post)
              "<main>\n<article>\n<h1>Photos</h1>\n")
      (let ((about (alist-get 'description album)))
        (when (and about (not (string-empty-p about)))
          (insert "<p>" (xml-escape-string about) "</p>\n")))
      (insert "<div class=\"photos\">\n")
      (dolist (p photos)
        (let* ((id (alist-get 'id p))
               (thumb (file-name-nondirectory (+blog--photo-file id "thumbnail")))
               (preview (file-name-nondirectory (+blog--photo-file id "preview")))
               (caption (or (alist-get 'description (alist-get 'exifInfo p)) ""))
               (date (let ((d (alist-get 'localDateTime p)))
                       (if d (format-time-string "%-d %b %Y" (date-to-time d)) ""))))
          (insert (format "<figure><a href=\"%s/%s\"><img src=\"%s/%s\" loading=\"lazy\" alt=\"%s\"></a><figcaption>%s</figcaption></figure>\n"
                          base preview base thumb (xml-escape-string caption)
                          (xml-escape-string (if (string-empty-p caption) date caption))))))
      (insert "</div>\n</article>\n</main>\n"
              "<footer class=\"site\">\n<p class=\"back\"><a href=\"/posts/\">← all posts</a></p>\n</footer>\n"
              "</body>\n</html>\n"))))

(provide 'blog)
;;; blog.el ends here
