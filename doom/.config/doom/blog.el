;;; blog.el --- ~/blog: the whole accapaula.neocities.org site, written in Org -*- lexical-binding: t; -*-
;;
;;   ~/blog/site/    the website, as it appears at accapaula.neocities.org/
;;                   page.org          becomes /page.html
;;                   folder/index.org  becomes /folder/ (any depth, any layout)
;;                   anything else (images, css, hand-written .html pages with
;;                   scripts, ...) is published exactly as it is
;;   blog sections   folders listed in `+blog-sections' (posts/, claudes-corner/)
;;                   get dated posts, a generated list, their own RSS feed and
;;                   older/newer links. Their index.org is the section's home
;;                   page (keep its #+INCLUDE line, which adds the list)
;;   ~/blog/drafts/  private: never pushed or published
;;   ~/blog/docs/    the built site, uploaded to Neocities (generated)
;;
;; Saving any Org file in site/ publishes: build, commit, upload what changed
;; to Neocities (neocities-sync.rb), back the repo up to a private GitHub repo.
;;
;; SPC n w  n new blog post · N new page · d new draft · m move this draft into a blog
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
;;   #+nav: none | show  links at the top (blog posts show them, pages don't)
;;   #+redirect_from: /old.html   old addresses that should land here
;;   blog posts only:
;;   #+date: <2026-12-05 Sat>     (add a time, <2026-12-05 Sat 18:00>, to order same-day posts)
;;   #+older: … / #+newer: …      your own older/newer link, or "none"
;;   #+unlisted: t       published, but not in the post list or the feed
;;
;; Links that start with / point at the site root: [[/][home]], [[/posts/][the blog]].

(require 'ox-publish)
(require 'xml)   ; xml-escape-string

(defvar +blog-dir (expand-file-name "~/blog/"))
(defvar +blog-site-url "https://accapaula.neocities.org/")
(defvar +blog-sync-script (expand-file-name "neocities-sync.rb" (file-name-directory (or load-file-name buffer-file-name))))

(defvar +blog-sections
  '(("posts" :title "Paul's personal blog" :nav "posts")
    ("claudes-corner" :title "Claude's corner" :nav "claude's corner"))
  "Folders of site/ that are blogs. Add one here to start another.")

(defun +blog--path (&rest parts) (apply #'file-name-concat +blog-dir parts))
(defun +blog--site (&rest parts) (apply #'file-name-concat +blog-dir "site" parts))
(defun +blog--section-dir (section &rest parts) (apply #'file-name-concat +blog-dir "site" section parts))
(defun +blog--posts (&rest parts) (apply #'+blog--section-dir "posts" parts))
(defun +blog--section-prop (section prop) (plist-get (cdr (assoc section +blog-sections)) prop))
(defun +blog--section-url (section) (concat +blog-site-url section "/"))
(defun +blog--project (section) (assoc (concat "blog-" section) org-publish-project-alist))

(defun +blog--section-of (file)
  "The blog section FILE belongs to, or nil."
  (seq-find (lambda (s) (file-in-directory-p file (+blog--section-dir s)))
            (mapcar #'car +blog-sections)))

;;; Page frame

(defvar +blog-default-back "← all posts" "Closing line of a blog post, unless it sets #+back.")
(defvar +blog-home-back "Take me home" "Closing line of a blog's home page.")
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
  (let ((section (+blog--section-of file)))
    (cond (section
           (if (equal (expand-file-name file) (expand-file-name (+blog--section-dir section "index.org")))
               'blog-home 'post))
          ((equal (expand-file-name file) (expand-file-name (+blog--site "index.org"))) 'site-home)
          (t 'page))))

(defun +blog--head (kind section)
  (concat "<meta charset=\"utf-8\">\n"
          "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
          "<link rel=\"stylesheet\" href=\"/style.css\">\n"
          "<link rel=\"stylesheet\" href=\"/site.css\">\n"
          "<link rel=\"stylesheet\" href=\"/season.css\">\n"
          ;; apply a saved light/dark choice before the page draws, then add the ☾/☀ button
          "<script>try{var t=localStorage.getItem('theme');if(t)document.documentElement.dataset.theme=t}catch(e){}</script>\n"
          "<script src=\"/theme.js\" defer></script>\n"
          "<script src=\"/status.js\" defer></script>\n"
          (if (and section (memq kind '(post blog-home)))
              (format "<link rel=\"alternate\" type=\"application/rss+xml\" title=\"%s\" href=\"/%s/rss.xml\">\n"
                      (xml-escape-string (+blog--section-prop section :title)) section)
            "")))

(defun +blog--post-files (section)
  "SECTION's posts for its feed and older/newer links (not its home, not unlisted ones)."
  (seq-remove (lambda (f) (or (member (file-name-nondirectory f) '("index.org" "posts-list.org"))
                              (+blog--unlisted-p f)))
              (org-publish-get-base-files (+blog--project section))))

(defun +blog--listed-posts (section)
  "SECTION's listed posts, newest first."
  (let ((project (+blog--project section)))
    (seq-sort-by (lambda (f) (org-publish-find-date f project))
                 (lambda (a b) (time-less-p b a))
                 (+blog--post-files section))))

(defun +blog--neighbour-link (section file target arrow-first)
  (let* ((href (file-relative-name (concat (file-name-sans-extension target) ".html")
                                   (file-name-directory file)))
         (title (xml-escape-string (org-publish-find-title target (+blog--project section)))))
    (format "<a href=\"%s\">%s</a>" href (if arrow-first (concat "← " title) (concat title " →")))))

(defun +blog--older-newer (section file info)
  (let* ((posts (+blog--listed-posts section))
         (tail (member file posts))
         (older (and tail (cadr tail)))
         (newer (and tail (car (last (seq-take-while (lambda (f) (not (equal f file))) posts)))))
         (part (lambda (prop default-target arrow-first class)
                 (let ((typed (+blog--keyword info prop)))
                   (cond ((equal typed "none") nil)
                         (typed (format "<span class=\"%s\">%s</span>" class (org-export-data (plist-get info prop) info)))
                         (default-target (format "<span class=\"%s\">%s</span>" class
                                                 (+blog--neighbour-link section file default-target arrow-first)))))))
         (o (funcall part :older older t "older"))
         (n (funcall part :newer newer nil "newer")))
    (when (or o n)
      (format "<nav class=\"older-newer\">%s%s</nav>\n" (or o "") (or n "")))))

(defun +blog--back-line (info kind section)
  (let* ((typed (+blog--keyword info :back))
         (default-text (pcase kind ('post +blog-default-back) ('blog-home +blog-home-back) (_ +blog-page-back)))
         (url (or (+blog--keyword info :back-url) (if (eq kind 'post) (concat "/" section "/") "/"))))
    (cond ((equal typed "none") nil)
          ((and (null typed) (eq kind 'site-home)) nil)       ; the home page has nowhere to go back to
          ((and typed (string-match-p "\\[\\[" typed))
           (format "<p class=\"back\">%s</p>\n" (org-export-data (plist-get info :back) info)))
          (t (format "<p class=\"back\"><a href=\"%s\">%s</a></p>\n" url
                     (if typed (org-export-data (plist-get info :back) info)
                       (xml-escape-string default-text)))))))

(defun +blog--nav (info &optional kind section)
  (let ((typed (+blog--keyword info :nav))
        (section (or section "posts")))
    (when (if typed (not (equal typed "none")) (memq kind '(post blog-home)))
      (format "<nav class=\"crumbs\"><a href=\"/\">home</a> · <a href=\"/%s/\">%s</a> · <a href=\"/%s/rss.xml\">rss</a></nav>\n"
              section (xml-escape-string (+blog--section-prop section :nav)) section))))

(defun +blog--template (contents info)
  (let* ((file (plist-get info :input-file))
         (kind (+blog--kind file))
         (section (+blog--section-of file))
         (unlisted (equal (+blog--keyword info :unlisted) "t"))
         (title (org-export-data (plist-get info :title) info))
         (title-text (replace-regexp-in-string "<[^>]+>" "" title))
         (tab (or (+blog--keyword info :tab)
                  (if (eq kind 'post) (concat title-text " · " (+blog--section-prop section :title)) title-text)))
         (raw-date (car (plist-get info :date)))
         (date (and (eq (org-element-type raw-date) 'timestamp)
                    (format-time-string "%-d %B %Y" (org-timestamp-to-time raw-date)))))
    (concat
     "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n" (+blog--head kind section)
     (format "<title>%s</title>\n" (xml-escape-string (replace-regexp-in-string "&[a-z]+;" "'" tab)))
     "</head>\n<body>\n"
     (or (+blog--nav info kind section) "")
     (format "<main>\n<article%s>\n<h1>%s</h1>\n" (if (eq kind 'blog-home) " class=\"home\"" "") title)
     contents
     (or (org-html-footnote-section info) "")
     "</article>\n</main>\n<footer class=\"site\">\n"
     (if (and (eq kind 'post) (not unlisted)) (or (+blog--older-newer section file info) "") "")
     (or (+blog--back-line info kind section) "")
     (if date (format "<p class=\"date\">%s</p>\n" date) "")
     "</footer>\n</body>\n</html>\n")))

;;; Blog post lists

(defun +blog--unlisted-p (file)
  "Non-nil if FILE has `#+unlisted: t'."
  (with-temp-buffer
    (insert-file-contents file nil 0 4000)
    (let ((case-fold-search t))
      (re-search-forward "^#\\+unlisted:[ \t]*\\(t\\|yes\\)[ \t]*$" nil t))))

(defun +blog--drop-home (section list)
  "LIST (an Org list as Lisp) without SECTION's home page or unlisted posts."
  (cons (car list)
        (delq nil (mapcar (lambda (item)
                            (unless (and (stringp (car item))
                                         (string-match "\\[\\[file:\\([^]]+\\.org\\)\\]" (car item))
                                         (let ((f (match-string 1 (car item))))
                                           (or (equal f "index.org")
                                               (+blog--unlisted-p (+blog--section-dir section f)))))
                              (mapcar (lambda (x) (if (and (consp x) (memq (car x) '(unordered ordered)))
                                                      (+blog--drop-home section x) x))
                                      item)))
                          (cdr list)))))

(defun +blog--sitemap-entry (entry style project)
  "List line: date and linked title; folders show as section names."
  (if (and (eq style 'tree) (directory-name-p entry))
      (capitalize (replace-regexp-in-string "-" " " (file-name-nondirectory (directory-file-name entry))))
    (format "~%s~ [[file:%s][%s]]"                ; the date shows as <code>, styled in site.css
            (format-time-string "%-d %b %Y" (org-publish-find-date entry project))
            entry
            (org-publish-find-title entry project))))

;;; Projects

(defun +blog--projects ()
  (let ((common '(:with-author nil :with-creator nil :with-toc nil :section-numbers nil
                  :time-stamp-file nil :html-table-attributes nil
                  :with-special-strings nil          ; -- and ... stay as typed
                  :html-doctype "html5" :html-html5-fancy t))
        (sections (mapcar #'car +blog-sections)))
    `(("site-pages"                     ; every Org page outside the blog sections
       :base-directory ,(+blog--site)
       :base-extension "org"
       :recursive t
       :exclude ,(concat "\\`\\(" (mapconcat #'regexp-quote sections "\\|") "\\)/")
       :publishing-directory ,(+blog--path "docs")
       :publishing-function +blog--publish-to-html
       ,@common)
      ,@(mapcar
         (lambda (section)
           `(,(concat "blog-" section)
             :base-directory ,(+blog--section-dir section)
             :base-extension "org"
             :recursive t
             :publishing-directory ,(+blog--path "docs" section)
             :publishing-function +blog--publish-to-html
             ,@common
             :exclude "posts-list\\.org"         ; pulled into index.org, not a page of its own
             :preparation-function                ; index.org's #+INCLUDE needs it to exist
             ,(lambda (_project)
                (let ((file (+blog--section-dir section "posts-list.org")))
                  (unless (file-exists-p file) (with-temp-file file))))
             :auto-sitemap t
             :sitemap-filename "posts-list.org"
             :sitemap-function ,(lambda (_title list) (org-list-to-org (+blog--drop-home section list)))
             :sitemap-style tree
             :sitemap-sort-files anti-chronologically
             :sitemap-format-entry +blog--sitemap-entry))
         sections)
      ("site-files"                     ; everything that isn't Org, copied as it is
       :base-directory ,(+blog--site)
       :base-extension any
       :recursive t
       :exclude "\\.org\\'\\|\\.DS_Store\\'\\|~\\'\\|\\`#\\|/#"
       :publishing-directory ,(+blog--path "docs")
       :publishing-function org-publish-attachment)
      ("site" :components ("site-pages" ,@(mapcar (lambda (s) (concat "blog-" s)) sections) "site-files")))))

(setq org-publish-project-alist (+blog--projects))

;;; Building

(defun +blog--slug (title)
  (string-trim (replace-regexp-in-string "[^a-z0-9]+" "-" (downcase title)) "-" "-"))

(defun +blog--header (title &optional post)
  (concat (format "#+title: %s\n" title)
          (if post (format "#+date: %s\n" (format-time-string "<%Y-%m-%d %a %H:%M>")) "")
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
  (setq org-publish-project-alist (+blog--projects))
  (+blog--build-photos)
  (let ((+blog--building t))
    (save-some-buffers t (lambda () (and buffer-file-name (file-in-directory-p buffer-file-name +blog-dir))))
    (let ((org-html-htmlize-output-type 'css))   ; code blocks without the editor theme's colours
      (org-publish "site" t)))
  (dolist (section (mapcar #'car +blog-sections))
    ;; Org always publishes the list file as a page too; it only belongs inside index.html
    (let ((stray (+blog--path "docs" section "posts-list.html")))
      (when (file-exists-p stray) (delete-file stray)))
    (+blog--write-rss section))
  (+blog--write-redirects)
  (+blog--write-status))

;;; Feeds

(defvar +blog-rss-items 20 "Posts in each feed, newest first.")

(defun +blog--post-html-body (file)
  "FILE's content as HTML, without the page around it."
  (with-temp-buffer
    (insert-file-contents file)
    (let ((default-directory (file-name-directory file))
          (org-html-htmlize-output-type 'css))
      (delay-mode-hooks (org-mode))
      (org-export-as 'blog-html nil nil t '(:with-toc nil :section-numbers nil :with-title nil :with-special-strings nil
                                           :html-doctype "html5" :html-html5-fancy t :html-table-attributes nil)))))

(defun +blog--xml-safe (text)
  "TEXT without control characters, which XML forbids (a stray C-q is enough)."
  (replace-regexp-in-string (rx (any (0 . 8) 11 12 (14 . 31))) "" text))

(defun +blog--write-rss (section)
  "Write docs/SECTION/rss.xml: the section's newest posts, in full."
  (let* ((project (+blog--project section))
         (title (+blog--section-prop section :title))
         (url (+blog--section-url section))
         (system-time-locale "C")
         (rfc822 (lambda (time) (format-time-string "%a, %d %b %Y %H:%M:%S +0000" time t)))
         (posts (seq-take (+blog--listed-posts section) +blog-rss-items)))
    (make-directory (+blog--path "docs" section) t)
    (with-temp-file (+blog--path "docs" section "rss.xml")
      (insert "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n"
              "<rss version=\"2.0\" xmlns:atom=\"http://www.w3.org/2005/Atom\">\n<channel>\n"
              (format "  <title>%s</title>\n  <link>%s</link>\n" (xml-escape-string title) url)
              (format "  <description>%s</description>\n" (xml-escape-string title))
              (format "  <atom:link href=\"%srss.xml\" rel=\"self\" type=\"application/rss+xml\"/>\n" url)
              "  <language>en</language>\n"
              (format "  <lastBuildDate>%s</lastBuildDate>\n" (funcall rfc822 nil)))
      (dolist (file posts)
        (let* ((link (concat url (file-name-sans-extension (file-relative-name file (+blog--section-dir section))) ".html"))
               (body (replace-regexp-in-string "]]>" "]]]]><![CDATA[>"
                                               (+blog--xml-safe (+blog--post-html-body file)))))
          (insert "  <item>\n"
                  (format "    <title>%s</title>\n" (xml-escape-string (+blog--xml-safe (org-publish-find-title file project))))
                  (format "    <link>%s</link>\n    <guid isPermaLink=\"true\">%s</guid>\n" link link)
                  (format "    <pubDate>%s</pubDate>\n" (funcall rfc822 (org-publish-find-date file project)))
                  "    <description><![CDATA[" body "]]></description>\n"
                  "  </item>\n")))
      (insert "</channel>\n</rss>\n"))))

;;; Commands

(defun +blog--read-section ()
  (let ((names (mapcar #'car +blog-sections)))
    (if (cdr names) (completing-read "Blog: " names nil t nil nil (car names)) (car names))))

(defun +blog/new-post (section title)
  "Start a post in a blog SECTION (pick a sub-folder for a sub-section)."
  (interactive (list (+blog--read-section) (read-string "Post title: ")))
  (let* ((dir (read-directory-name "Folder: " (file-name-as-directory (+blog--section-dir section))))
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
  "Move this draft into a blog, adding a title and date if it has none."
  (interactive)
  (let ((src (buffer-file-name)))
    (unless (and src (file-in-directory-p src (+blog--path "drafts")))
      (user-error "This isn't a draft in %s" (+blog--path "drafts")))
    (let* ((section (+blog--read-section))
           (dir (read-directory-name "Move into folder: " (file-name-as-directory (+blog--section-dir section))))
           (dest (expand-file-name (file-name-nondirectory src) dir)))
      (when (file-exists-p dest) (user-error "%s already exists" dest))
      (save-excursion
        (goto-char (point-min))
        (let ((case-fold-search t) (head ""))
          (unless (save-excursion (re-search-forward "^#\\+title:" nil t))
            (setq head (format "#+title: %s\n"
                               (capitalize (replace-regexp-in-string "-" " " (file-name-base src))))))
          (unless (save-excursion (re-search-forward "^#\\+date:" nil t))
            (setq head (concat head (format "#+date: %s\n" (format-time-string "<%Y-%m-%d %a %H:%M>")))))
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
  (let ((size (+blog--site-size)))
    (when (> size (* 0.9 +blog-site-budget))
      (display-warning 'blog (format "The site is %.0f MB of Neocities' %.0f MB; time to prune the album."
                                     (/ size 1e6) (/ +blog-site-budget 1e6)))))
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
                            ;; photos taken out of the album don't count towards the delete limit
                            " --free-delete " (shell-quote-argument (concat +blog-photos-dir "/photos/"))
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
       :desc "Move draft to a blog" "m" #'+blog/promote
       :desc "Preview locally"     "v" #'+blog/preview
       :desc "Publish"             "p" #'+blog/publish
       :desc "Open live site"      "o" #'+blog/open-site
       :desc "Find site file"      "f" #'+blog/find-file
       :desc "Open site folder"    "w" #'+blog/open-folder))

;;; Camera reel: a photo page fed by an Immich album, stored on Neocities
;;
;; Publishing refreshes a local copy of the album (Immich's own web-size
;; copies, which carry no location or camera data) in `+blog-photos-cache',
;; copies it into docs/camera-reel/photos/, and writes the page from it. If
;; Immich isn't running, the last copy is used, so the page never empties.
;; Photos stay out of git (docs/camera-reel/photos/ is in .gitignore).
;; Taking a photo out of the album removes it from the site on the next publish.
;;
;; The Immich address and API key come from imtui's config at build time and
;; are never written anywhere.

(defvar +blog-photos-album nil "Name of the Immich album shown in the camera reel, or nil for none.")
(defvar +blog-photos-dir "camera-reel" "Where the camera reel lives on the site.")
(defvar +blog-photos-old-dirs '("immich-corner") "Earlier addresses of the camera reel; they redirect to it.")
(defvar +blog-photos-title "Camera reel")
(defvar +blog-photos-cache (expand-file-name "~/.cache/blog-photos/") "Local copy of the album.")
(defvar +blog-immich-config (expand-file-name "~/.config/imtui/config.toml"))
(defvar +blog-site-budget (* 1000 1000 1000) "Neocities' storage on the free plan, in bytes.")

(defun +blog--photos-enabled-p () (and +blog-photos-album t))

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
      (let ((res (alist-get 'assets (+blog--immich-request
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
  "The cached file for photo ID at SIZE, if downloaded."
  (car (file-expand-wildcards (expand-file-name (format "%s-%s.*" id size) +blog-photos-cache))))

(defun +blog--photos-meta-file () (expand-file-name "album.json" +blog-photos-cache))

(defun +blog--refresh-photo-cache ()
  "Bring the local copy in line with the Immich album. Signals an error if Immich can't be reached."
  (let* ((album (+blog--immich-album))
         (photos (+blog--immich-album-photos (alist-get 'id album)))
         keep)
    (make-directory +blog-photos-cache t)
    (dolist (p photos)
      (let ((id (alist-get 'id p)))
        (dolist (size '("thumbnail" "preview"))
          (let ((file (+blog--photo-file id size)))
            (unless file
              (let* ((got (+blog--immich-request (format "/api/assets/%s/thumbnail?size=%s" id size) nil t))
                     (ext (if (equal (cdr got) "image/webp") "webp" "jpg")))
                (setq file (expand-file-name (format "%s-%s.%s" id size ext) +blog-photos-cache))
                (+blog--save-bytes (car got) file)))
            (push file keep)))))
    (dolist (f (directory-files +blog-photos-cache t "\\.\\(jpg\\|webp\\)\\'"))
      (unless (member f keep) (delete-file f)))
    ;; only what the page needs: no file names, places or camera details
    (with-temp-file (+blog--photos-meta-file)
      (insert (json-encode
               `((description . ,(or (alist-get 'description album) ""))
                 (photos . ,(vconcat
                             (mapcar (lambda (p)
                                       `((id . ,(alist-get 'id p))
                                         (date . ,(or (alist-get 'localDateTime p) ""))
                                         (caption . ,(or (alist-get 'description (alist-get 'exifInfo p)) ""))))
                                     photos)))))))
    (length photos)))

(defun +blog--build-photos ()
  "Refresh the camera reel: update the local copy if Immich is running, then
put the photos and their page into docs/."
  (when (+blog--photos-enabled-p)
    (let ((note (condition-case err
                    (format "%d photos from Immich" (+blog--refresh-photo-cache))
                  (error (format "Immich not refreshed (%s); using the last copy" (error-message-string err))))))
      (when (file-exists-p (+blog--photos-meta-file))
        (let* ((meta (with-temp-buffer (insert-file-contents (+blog--photos-meta-file))
                                       (json-parse-buffer :object-type 'alist :array-type 'list)))
               (out (+blog--path "docs" +blog-photos-dir "photos")))
          (make-directory out t)
          (dolist (f (directory-files +blog-photos-cache t "\\.\\(jpg\\|webp\\)\\'"))
            (let ((dest (expand-file-name (file-name-nondirectory f) out)))
              (unless (and (file-exists-p dest) (= (file-attribute-size (file-attributes dest))
                                                   (file-attribute-size (file-attributes f))))
                (copy-file f dest t))))
          (dolist (f (directory-files out t "\\.\\(jpg\\|webp\\)\\'"))
            (unless (file-exists-p (expand-file-name (file-name-nondirectory f) +blog-photos-cache))
              (delete-file f)))
          (+blog--write-photos-page meta)
          ;; the reel's earlier addresses send visitors here
          (dolist (old +blog-photos-old-dirs)
            (let ((stub (+blog--path "docs" old "index.html")) (target (concat "/" +blog-photos-dir "/")))
              (make-directory (file-name-directory stub) t)
              (with-temp-file stub
                (insert (format "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n<title>Moved</title>\n<link rel=\"canonical\" href=\"%s\">\n<meta http-equiv=\"refresh\" content=\"0; url=%s\">\n</head>\n<body>\n<p>This page moved to <a href=\"%s\">%s</a>.</p>\n</body>\n</html>\n"
                                target target target target)))))))
      (message "Camera reel: %s" note))))

(defun +blog--write-photos-page (meta)
  (let ((page (+blog--path "docs" +blog-photos-dir "index.html"))
        (about (alist-get 'description meta)))
    (with-temp-file page
      (insert "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n" (+blog--head 'page nil)
              (format "<title>%s</title>\n" (xml-escape-string +blog-photos-title))
              "</head>\n<body>\n<main>\n<article>\n"
              (format "<h1>%s</h1>\n" (xml-escape-string +blog-photos-title))
              (if (and about (not (string-empty-p about))) (format "<p>%s</p>\n" (xml-escape-string about)) "")
              "<div class=\"photos reel\">\n")
      (let ((frame 0))
      (dolist (p (alist-get 'photos meta))
        (let* ((id (alist-get 'id p))
               (thumb (+blog--photo-file id "thumbnail"))
               (preview (+blog--photo-file id "preview"))
               (caption (alist-get 'caption p))
               (date (let ((d (alist-get 'date p)))
                       (if (string-empty-p d) "" (format-time-string "%-d %b %Y" (date-to-time d))))))
          (when (and thumb preview)
            (setq frame (1+ frame))
            (insert (format "<figure><a href=\"photos/%s\"><img src=\"photos/%s\" loading=\"lazy\" alt=\"%s\"></a><figcaption><span class=\"frame\">%02d</span>%s</figcaption></figure>\n"
                            (file-name-nondirectory preview) (file-name-nondirectory thumb)
                            (xml-escape-string caption) frame
                            (xml-escape-string (if (string-empty-p caption) date caption))))))))
      (insert "</div>\n</article>\n</main>\n"
              "<footer class=\"site\">\n<p class=\"back\"><a href=\"/\">← home</a></p>\n</footer>\n"
              "</body>\n</html>\n"))))

(defun +blog--site-size ()
  "Bytes in docs/, i.e. what the site takes on Neocities."
  (apply #'+ (mapcar (lambda (f) (file-attribute-size (file-attributes f)))
                     (directory-files-recursively (+blog--path "docs") "" nil))))

;;; Status: a little "what I'm up to" pill on every page
;;
;; `SPC n w s' asks what you're up to, adds it to ~/blog/status.org (newest
;; first; the history stays on your Mac) and publishes. The site only gets
;; status.js, which draws the pill in the bottom-left corner and shows how long
;; ago it was set, like a WhatsApp status.

(defvar +blog-status-file (expand-file-name "status.org" +blog-dir))

(defun +blog--current-status ()
  "(TIME-STRING . TEXT) of the newest status, or nil."
  (when (file-exists-p +blog-status-file)
    (with-temp-buffer
      (insert-file-contents +blog-status-file)
      (goto-char (point-min))
      (when (re-search-forward "^- <\\([^>]+\\)> \\(.+\\)$" nil t)
        (cons (match-string 1) (string-trim (match-string 2)))))))

(defun +blog--write-status ()
  "Write docs/status.js from the newest status (an empty script when there is none)."
  (let ((status (+blog--current-status)))
    (with-temp-file (+blog--path "docs" "status.js")
      (insert "// What Paul is up to. Generated from status.org by blog.el; edit with SPC n w s.\n")
      (when status
        (insert
         (format "window.SITE_STATUS = %s;\n"
                 (json-encode `((text . ,(cdr status))
                                (time . ,(format-time-string "%FT%T%z" (org-time-string-to-time (car status)))))))
         "(function () {
  var s = window.SITE_STATUS;
  if (!s || !s.text) return;
  function ago(iso) {
    var mins = Math.max(0, Math.round((Date.now() - new Date(iso.replace(/([+-]\\d\\d)(\\d\\d)$/, '$1:$2'))) / 60000));
    if (mins < 1) return 'just now';
    if (mins < 60) return mins + 'm ago';
    var h = Math.round(mins / 60); if (h < 24) return h + 'h ago';
    var d = Math.round(h / 24); return d < 30 ? d + 'd ago' : 'a while ago';
  }
  document.addEventListener('DOMContentLoaded', function () {
    var pill = document.createElement('aside');
    pill.className = 'status-pill';
    pill.setAttribute('role', 'status');
    pill.title = 'What Paul is up to';
    var dot = document.createElement('span'); dot.className = 'dot';
    var text = document.createElement('span'); text.className = 'text'; text.textContent = s.text;
    var when = document.createElement('span'); when.className = 'ago'; when.textContent = ago(s.time);
    pill.append(dot, text, when);
    pill.addEventListener('click', function () { pill.classList.toggle('open'); });
    document.body.appendChild(pill);
  });
})();
")))))

(defun +blog/set-status (text)
  "Set what you're up to right now, and publish it."
  (interactive (list (read-string "What are you up to? " (cdr (+blog--current-status)))))
  (when (string-empty-p (string-trim text)) (user-error "Status is empty"))
  (with-temp-buffer
    (when (file-exists-p +blog-status-file) (insert-file-contents +blog-status-file))
    (goto-char (point-min))
    (unless (looking-at "#\\+title:")
      (insert "#+title: Status history\n# Newest first. SPC n w s adds a line; the newest one is on the website.\n\n"))
    (goto-char (point-min))
    (if (re-search-forward "^- <" nil t) (goto-char (line-beginning-position)) (goto-char (point-max)))
    (insert (format "- %s %s\n" (format-time-string "<%Y-%m-%d %a %H:%M>") (string-trim text)))
    (write-region nil nil +blog-status-file))
  (+blog/publish)
  (message "Status: %s" text))

;;; Image picker for posts and pages
;;
;; `SPC n w i' in an Org page under site/ shows the photos in the camera reel's
;; album as thumbnails. Pick one (RET or click), give it a caption, and it's
;; copied into an images/ folder next to the page and inserted where you were.
;; `f' picks any image from your Mac instead: it's turned upright, stripped of
;; all metadata (location included) and resized for the web before it's copied.

(defvar-local +blog--picker-target nil "Marker where the picked image goes.")

(define-derived-mode +blog-image-picker-mode special-mode "Pick image"
  "Pick a photo to put in a page.")

(defun +blog--images-dir (page-file)
  (expand-file-name "images" (file-name-directory page-file)))

(defun +blog--insert-image-link (target file caption)
  "Insert FILE (inside the page's images/ folder) at marker TARGET, with CAPTION."
  (with-current-buffer (marker-buffer target)
    (save-excursion
      (goto-char target)
      (unless (bolp) (insert "\n"))
      (unless (string-empty-p caption) (insert "#+caption: " caption "\n"))
      (insert (format "[[file:%s]]\n" (file-relative-name file (file-name-directory (buffer-file-name))))))
    (message "Inserted %s. Saving publishes it." (file-name-nondirectory file))))

(defun +blog--pick-album-photo (target id caption)
  (let* ((page (buffer-file-name (marker-buffer target)))
         (src (+blog--photo-file id "preview"))
         (dir (+blog--images-dir page))
         (dest (expand-file-name (concat id "." (file-name-extension src)) dir)))
    (make-directory dir t)
    (unless (file-exists-p dest) (copy-file src dest))
    (+blog--insert-image-link target dest (read-string "Caption (optional): " caption))))

(defun +blog--pick-file (target)
  "Pick an image from disk, clean it and copy it next to the page."
  (let* ((src (read-file-name "Image: " "~/Pictures/" nil t))
         (page (buffer-file-name (marker-buffer target)))
         (dir (+blog--images-dir page))
         (dest (expand-file-name (concat (+blog--slug (file-name-base src)) ".jpg") dir)))
    (make-directory dir t)
    (when (file-exists-p dest) (user-error "%s already exists" dest))
    ;; upright, no metadata (no GPS, no camera details), at most 1600px, as JPEG
    (unless (zerop (call-process "magick" nil nil nil (expand-file-name src)
                                 "-auto-orient" "-strip" "-resize" "1600x1600>" "-quality" "85" dest))
      (user-error "Couldn't convert %s" src))
    (+blog--insert-image-link target dest (read-string "Caption (optional): "))))

(defun +blog/insert-image ()
  "Pick a photo from the camera reel's album (or any image with `f') for this page."
  (interactive)
  (unless (and buffer-file-name (derived-mode-p 'org-mode) (file-in-directory-p buffer-file-name (+blog--site)))
    (user-error "Open a page under %s first" (abbreviate-file-name (+blog--site))))
  (let* ((target (point-marker))
         (meta (and (file-exists-p (+blog--photos-meta-file))
                    (with-temp-buffer (insert-file-contents (+blog--photos-meta-file))
                                      (json-parse-buffer :object-type 'alist :array-type 'list))))
         (photos (seq-filter (lambda (p) (+blog--photo-file (alist-get 'id p) "thumbnail"))
                             (alist-get 'photos meta)))
         (buf (get-buffer-create "*Pick an image*")))
    (with-current-buffer buf
      (+blog-image-picker-mode)
      (setq +blog--picker-target target)
      (let ((inhibit-read-only t)
            (per-row (max 1 (/ (window-pixel-width (selected-window)) 180))))
        (erase-buffer)
        (insert (propertize "Pick a photo" 'face '(:height 1.3 :weight bold))
                (propertize (format "   for %s\n" (file-name-nondirectory (buffer-file-name (marker-buffer target))))
                            'face 'shadow)
                (propertize "RET or click: insert · f: an image from your Mac · q: close\n\n" 'face 'shadow))
        (if (null photos)
            (insert "No album photos yet. Publish once with Immich running, or press f to pick a file.\n")
          (seq-do-indexed
           (lambda (p i)
             (let ((id (alist-get 'id p)) (caption (alist-get 'caption p)))
               (insert-text-button
                " " 'display (create-image (+blog--photo-file id "thumbnail") nil nil :max-width 160 :max-height 120 :margin 6)
                'action (lambda (_) (let ((tgt +blog--picker-target)) (quit-window) (+blog--pick-album-photo tgt id caption)))
                'help-echo (let ((d (alist-get 'date p))) (if (string-empty-p d) "photo" (substring d 0 10)))
                'follow-link t)
               (when (zerop (% (1+ i) per-row)) (insert "\n"))))
           photos))
        (goto-char (point-min))
        (forward-button 1 nil nil t)))
    (pop-to-buffer buf)))

(map! :map +blog-image-picker-mode-map
      :n "RET" #'push-button
      :n "f" (cmd! (let ((tgt +blog--picker-target)) (quit-window) (+blog--pick-file tgt)))
      :n "q" #'quit-window
      :n "l" #'forward-button :n "h" #'backward-button
      "RET" #'push-button
      "f" (cmd! (let ((tgt +blog--picker-target)) (quit-window) (+blog--pick-file tgt)))
      "q" #'quit-window)

(map! :leader
      (:prefix "n w"
       :desc "Set my status"       "s" #'+blog/set-status
       :desc "Insert an image"     "i" #'+blog/insert-image))


(provide 'blog)
;;; blog.el ends here
