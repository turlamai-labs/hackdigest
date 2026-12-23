#lang racket/base

;; CLI contract (issue #78): every command prints one sorted-key JSON
;; object, keeps the offline digest deterministic on the fixed fixture
;; and uses the documented exit codes. `fetch` needs the network, so only
;; its pure story normalisation is tested here. Golden files live in
;; backend/tests/golden; regenerate with
;; HACKDIGEST_UPDATE_GOLDEN=1 raco test backend/tests/cli-test.rkt.

(require json
         rackunit
         racket/file
         racket/list
         racket/port
         racket/runtime-path
         racket/string
         "../cli.rkt"
         "../operations.rkt")

(define-runtime-path here ".")
(define repo-root (build-path here ".." ".."))
(define fixture (build-path here "fixtures" "stories.json"))
(define golden-dir (build-path here "golden"))
;; Git may check files out with CRLF on Windows; compare content only.
(define (lf s) (string-replace s "\r\n" "\n"))
(define update-golden? (equal? (getenv "HACKDIGEST_UPDATE_GOLDEN") "1"))

(define (run->jsexpr+code . argv)
  (define out (open-output-string))
  (define code (run argv out))
  (define text (get-output-string out))
  (values (with-input-from-string text read-json) code text))

(define (run->last-json+code . argv)
  (define out (open-output-string))
  (define code (run argv out))
  (define lines (string-split (get-output-string out) "\n"))
  (values (with-input-from-string (last (filter non-empty-string? lines)) read-json) code))

;; Paths differ per machine; drop them recursively before comparing.
(define (normalize v)
  (if (hash? v)
      (for/hasheq ([(k x) (in-hash v)] #:unless (member k (list 'path "path" 'file "file")))
        (values k (normalize x)))
      v))

(define (check-golden name jsexpr text)
  (define expected-file (build-path golden-dir name))
  (cond
    [update-golden?
     (make-directory* golden-dir)
     (with-output-to-file expected-file (lambda () (displayln (lf text))) #:exists 'replace)]
    [else
     (check-equal? (normalize jsexpr) (normalize (with-input-from-file expected-file read-json)))]))

(define cli-suite
  (test-suite
   "cli"

   (test-case "operations table lists the three commands and matches the doc"
     (define-values (h code ignored-text) (run->jsexpr+code "operations"))
     (check-true (hash-ref h 'ok))
     (check-equal? code exit-ok)
     (check-equal? (map (lambda (op) (hash-ref op 'command)) (hash-ref h 'operations))
                   (list "fetch" "digest" "operations"))
     (define md (string-trim (file->string (build-path repo-root "docs" "AGENT-OPERATIONS.md"))))
     (define rendered (string-trim (operations->markdown)))
     (check-equal? (lf md) (lf rendered) "docs/AGENT-OPERATIONS.md drifted from backend/operations.rkt; regenerate it"))

   (test-case "digest is deterministic and labelled in the requested language"
     (define-values (h code text) (run->jsexpr+code "digest" (path->string fixture) "--lang" "en"))
     (check-equal? code exit-ok)
     (define d (hash-ref h 'digest))
     (check-equal? (hash-ref d 'schema) "hackdigest.digest/1")
     (check-equal? (hash-ref d 'stories) 6)
     (check-equal? (hash-ref d 'totalScore) 1036)
     (check-equal? (hash-ref d 'totalComments) 465)
     (check-equal? (hash-ref (hash-ref d 'labels) 'digest) "Front page digest")
     ;; equal scores are ordered by id, never by hash order
     (check-equal? (map (lambda (t) (hash-ref t 'id)) (hash-ref d 'top)) '(101 102 103 104 105 106))
     (check-equal? (hash-ref d 'domains)
                   (list (hasheq 'domain "github.com" 'count 3)
                         (hasheq 'domain "en.wikipedia.org" 'count 1)
                         (hasheq 'domain "racket-lang.org" 'count 1)))
     (define-values (h2 code2 text2) (run->jsexpr+code "digest" (path->string fixture) "--top" "2"))
     (check-equal? code2 exit-ok)
     (check-equal? (map (lambda (t) (hash-ref t 'rank)) (hash-ref (hash-ref h2 'digest) 'top)) '(1 2))
     (check-equal? (hash-ref (hash-ref (hash-ref h2 'digest) 'labels) 'digest) "首页摘要")
     (check-golden "digest-en.json" h text)
     (check-golden "digest-zh-top2.json" h2 text2))

   (test-case "digest --output writes the file and prints a receipt"
     (define tmp (make-temporary-file "hackdigest-digest-~a.json"))
     (dynamic-wind
       void
       (lambda ()
         (define-values (h code ignored-text)
           (run->jsexpr+code "digest" (path->string fixture) "--output" (path->string tmp)))
         (check-equal? code exit-ok)
         (check-equal? (hash-ref h 'stories) 6)
         (define on-disk (with-input-from-file tmp read-json))
         (check-equal? (hash-ref (hash-ref on-disk 'digest) 'stories) 6))
       (lambda () (delete-file tmp))))

   (test-case "fetch normalises a Hacker News item into the story shape"
     (define story
       (story->digest-story (hasheq 'id 7 'type 'story 'by "someone" 'time 5 'title "A title"
                                    'url "https://Example.com/Path" 'score 10 'descendants 3 'kids '(1 2))))
     (check-equal? story
                   (hasheq 'id 7 'title "A title" 'url "https://Example.com/Path" 'score 10 'comments 3
                           'domain "example.com" 'time 5 'by "someone")))

   (test-case "usage errors exit 2 with a JSON error object"
     (define-values (h0 c0) (run->last-json+code))
     (check-equal? c0 exit-usage)
     (check-false (hash-ref h0 'ok))
     (define-values (h1 c1 ignored1) (run->jsexpr+code "digest"))
     (check-equal? c1 exit-usage)
     (define-values (h2 c2 ignored2) (run->jsexpr+code "digest" "x" "--lang" "fr"))
     (check-equal? c2 exit-usage)
     (define-values (h3 c3 ignored3) (run->jsexpr+code "digest" "x" "--top" "0"))
     (check-equal? c3 exit-usage)
     (define-values (h4 c4) (run->last-json+code "bogus"))
     (check-equal? c4 exit-usage))

   (test-case "missing and unusable files exit 1"
     (define-values (h code ignored-text) (run->jsexpr+code "digest" "/nonexistent/stories.json"))
     (check-equal? code exit-failure)
     (check-equal? (hash-ref (hash-ref h 'error) 'code) "file-missing")
     (define tmp (make-temporary-file "not-stories-~a.json"))
     (dynamic-wind
       void
       (lambda ()
         (call-with-output-file* tmp #:exists 'truncate (lambda (p) (display "{\"no\":\"list\"}" p)))
         (define-values (h2 code2 ignored-text2) (run->jsexpr+code "digest" (path->string tmp)))
         (check-equal? code2 exit-failure)
         (check-equal? (hash-ref (hash-ref h2 'error) 'code) "stories-unusable"))
       (lambda () (delete-file tmp))))))

(module+ test
  (require rackunit/text-ui)
  (run-tests cli-suite))
