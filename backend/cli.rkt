#lang racket/base

;; HackDigest CLI — the one-shot entry next to the web UI (issue #78):
;; fetch a Hacker News feed to a JSON file and build the deterministic
;; offline digest from such a file in the requested language. Every
;; command prints one JSON object (sorted keys) and exits 0 success ·
;; 1 failure · 2 usage error. The model-written digests (thread, TL;DR,
;; daily) need an API key and stay in the app.

(require json
         racket/format
         racket/list
         racket/path
         racket/string
         net/url
         "operations.rkt")

(provide run
         write-cli-json
         usage-text
         story->digest-story
         build-digest)

(struct cli-error (code message exit) #:transparent)

(define (failure code message) (cli-error code message exit-failure))
(define (usage code message) (cli-error code message exit-usage))

(define usage-text
  (string-append
   "usage: racket cli/main.rkt <command> ...\n"
   "commands:\n"
   "  fetch [--feed top|new|best|ask|show|job] [--limit N] [--output <stories.json>]   Hacker News feed to JSON\n"
   "  digest <stories.json> [--lang zh|en] [--top N] [--output <digest.json>]         offline front-page digest\n"
   "  operations                                                                     the agent operation table\n"))

(define feeds '(("top" . "topstories") ("new" . "newstories") ("best" . "beststories")
               ("ask" . "askstories") ("show" . "showstories") ("job" . "jobstories")))

;; ------------------------------------------------------------- JSON writing

;; Sorted keys on one line: the output is a contract (golden tests), so
;; its shape must not depend on hash iteration order.
(define (write-cli-json out v)
  (cond
    [(hash? v)
     (display "{" out)
     (define keys (sort (hash-keys v) string<? #:key (lambda (k) (if (symbol? k) (symbol->string k) k))))
     (for ([k (in-list keys)] [i (in-naturals)])
       (unless (zero? i) (display "," out))
       (display (jsexpr->string (if (symbol? k) (symbol->string k) k)) out)
       (display ":" out)
       (write-cli-json out (hash-ref v k)))
     (display "}" out)]
    [(list? v)
     (display "[" out)
     (for ([item (in-list v)] [i (in-naturals)])
       (unless (zero? i) (display "," out))
       (write-cli-json out item))
     (display "]" out)]
    [(eq? v #t) (display "true" out)]
    [(eq? v #f) (display "false" out)]
    [(eq? v 'null) (display "null" out)]
    [(string? v) (display (jsexpr->string v) out)]
    [(number? v) (display (~a v) out)]
    [(symbol? v) (display (jsexpr->string (symbol->string v)) out)]
    [else (error 'cli "cannot serialize ~s" v)]))

(define (emit out v)
  (write-cli-json out v)
  (newline out))

(define (ok command . fields)
  (define h (make-hasheq (list (cons 'ok #t) (cons 'command command))))
  (let loop ([fs fields])
    (unless (null? fs)
      (hash-set! h (car fs) (cadr fs))
      (loop (cddr fs))))
  h)

(define (error-json command code message)
  (hasheq 'ok #f 'command command 'error (hasheq 'code code 'message message)))

;; With --output the document goes to the file and stdout gets a short
;; receipt; without it the document itself is printed.
(define (emit-to out output v . fields)
  (if output
      (begin
        (call-with-output-file output #:exists 'replace
          (lambda (port) (write-cli-json port v) (newline port)))
        (emit out (apply ok (hash-ref v 'command) 'path (path->string (simplify-path output)) fields)))
      (emit out v)))

;; -------------------------------------------------------------------- entry

(define (parse-options args value-flags)
  (define opts (make-hash))
  (let loop ([rest args] [positional '()])
    (cond
      [(null? rest) (values opts (reverse positional))]
      [(member (car rest) value-flags)
       => (lambda (flag)
            (when (null? (cdr rest))
              (raise (usage "usage" (format "~a needs a value" (car flag)))))
            (hash-set! opts (car flag) (cadr rest))
            (loop (cddr rest) positional))]
      [(string-prefix? (car rest) "--")
       (raise (usage "usage" (format "unknown option ~a" (car rest))))]
      [else (loop (cdr rest) (cons (car rest) positional))])))

(define (run argv [out (current-output-port)])
  (define current-command (make-parameter "unknown"))
  (with-handlers ([cli-error?
                   (lambda (e)
                     (emit out (error-json (current-command) (cli-error-code e) (cli-error-message e)))
                     (cli-error-exit e))]
                  [exn:fail?
                   (lambda (e)
                     (emit out (error-json (current-command) "internal" (exn-message e)))
                     exit-failure)])
    (cond
      [(null? argv)
       (display usage-text out)
       (emit out (error-json "unknown" "usage" "no command given"))
       exit-usage]
      [else
       (define command (car argv))
       (unless (member command CLI-COMMANDS)
         (display usage-text out)
         (raise (usage "unknown-command" (format "unknown command ~a" command))))
       (current-command command)
       (cond
         [(string=? command "fetch") (cmd-fetch (cdr argv) out)]
         [(string=? command "digest") (cmd-digest (cdr argv) out)]
         [else (emit out (ok "operations" 'operations (agent-operations))) exit-ok])])))

(define (positive-int-option opts flag default)
  (define raw (hash-ref opts flag #f))
  (cond
    [(not raw) default]
    [else
     (define n (string->number raw))
     (unless (and (exact-positive-integer? n) (<= n 500))
       (raise (usage "usage" (format "~a must be an integer in 1..500" flag))))
     n]))

;; ------------------------------------------------------------------ fetch

(define (hn-json path)
  (define u (string->url (string-append "https://hacker-news.firebaseio.com/v0/" path)))
  (define port (get-pure-port u))
  (dynamic-wind
    void
    (lambda () (read-json port))
    (lambda () (close-input-port port))))

;; JSON null reads as the symbol 'null; treat it as "absent".
(define (json-ref h k [default #f])
  (define v (hash-ref h k default))
  (if (eq? v 'null) default v))

;; HN item -> the story shape the digest works on (same fields the app's
;; DailyStory carries, plus time/by for sorting and display).
(define (story->digest-story item)
  (define url (json-ref item 'url))
  (hasheq 'id (json-ref item 'id)
          'title (json-ref item 'title "")
          'url url
          'score (json-ref item 'score 0)
          'comments (json-ref item 'descendants 0)
          'domain (and url (domain-of url))
          'time (json-ref item 'time 0)
          'by (json-ref item 'by)))

(define (domain-of url)
  (with-handlers ([exn:fail? (lambda (_) #f)])
    (define host (url-host (string->url url)))
    (and host (string-downcase host))))

(define (cmd-fetch args out)
  (define-values (opts ignored-positional) (parse-options args '("--feed" "--limit" "--output")))
  (define feed (hash-ref opts "--feed" "top"))
  (define path (assoc feed feeds))
  (unless path
    (raise (usage "usage" "--feed must be one of top, new, best, ask, show, job")))
  (define limit (positive-int-option opts "--limit" 30))
  (define output (hash-ref opts "--output" #f))
  (define ids
    (with-handlers ([exn:fail? (lambda (e) (raise (failure "hn-unreachable" (exn-message e))))])
      (hn-json (string-append (cdr path) ".json"))))
  (unless (list? ids)
    (raise (failure "hn-unreachable" "the feed did not return a list of story ids")))
  (define stories
    (for/list ([id (in-list (take ids (min limit (length ids))))])
      (define item
        (with-handlers ([exn:fail? (lambda (e) (raise (failure "hn-unreachable" (exn-message e))))])
          (hn-json (format "item/~a.json" id))))
      (unless (and (hash? item) (hash-ref item 'title #f))
        (raise (failure "hn-item-unusable" (format "story ~a has no title" id))))
      (story->digest-story item)))
  (define result (hasheq 'ok #t 'command "fetch" 'feed feed 'stories stories))
  (emit-to out output result 'feed feed 'count (length stories))
  exit-ok)

;; ----------------------------------------------------------------- digest

(define labels
  (hash "en" (hasheq 'digest "Front page digest" 'stories "stories" 'points "points" 'comments "comments"
                     'top "Top stories" 'domains "Most linked domains")
        "zh" (hasheq 'digest "首页摘要" 'stories "条新闻" 'points "分" 'comments "条评论"
                     'top "得分最高的新闻" 'domains "出现最多的域名")))

(define (normalize-story v)
  (unless (and (hash? v) (json-ref v 'id))
    (raise (failure "stories-unusable" "every story needs an id")))
  (hasheq 'id (json-ref v 'id)
          'title (json-ref v 'title "")
          'url (json-ref v 'url)
          'score (json-ref v 'score 0)
          'comments (json-ref v 'comments (json-ref v 'descendants 0))
          'domain (json-ref v 'domain)
          'time (json-ref v 'time 0)
          'by (json-ref v 'by)))

;; Deterministic offline digest: counts, the top stories by score (ties
;; by id so the order never depends on hash iteration), domains by count.
(define (build-digest stories lang top-n)
  (define sorted
    (sort stories (lambda (a b)
                    (or (> (hash-ref a 'score) (hash-ref b 'score))
                        (and (= (hash-ref a 'score) (hash-ref b 'score))
                             (< (hash-ref a 'id) (hash-ref b 'id)))))))
  (define domain-counts
    (let loop ([rest sorted] [acc (hash)])
      (if (null? rest)
          acc
          (loop (cdr rest)
                (let ([d (hash-ref (car rest) 'domain #f)])
                  (if d (hash-update acc d add1 0) acc))))))
  (define domains
    (take (sort (for/list ([(d n) (in-hash domain-counts)]) (hasheq 'domain d 'count n))
                (lambda (a b) (or (> (hash-ref a 'count) (hash-ref b 'count))
                                  (and (= (hash-ref a 'count) (hash-ref b 'count))
                                       (string<? (hash-ref a 'domain) (hash-ref b 'domain))))))
          (min 10 (hash-count domain-counts))))
  (hasheq 'schema "hackdigest.digest/1"
          'lang lang
          'labels (hash-ref labels lang)
          'stories (length stories)
          'totalScore (for/sum ([s (in-list stories)]) (hash-ref s 'score))
          'totalComments (for/sum ([s (in-list stories)]) (hash-ref s 'comments))
          'top (for/list ([s (in-list (take sorted (min top-n (length sorted))))] [rank (in-naturals 1)])
                 (hasheq 'rank rank 'id (hash-ref s 'id) 'title (hash-ref s 'title) 'score (hash-ref s 'score)
                         'comments (hash-ref s 'comments) 'domain (hash-ref s 'domain)))
          'domains domains))

(define (cmd-digest args out)
  (define-values (opts positional) (parse-options args '("--lang" "--top" "--output")))
  (unless (pair? positional)
    (raise (usage "usage" "a stories.json path is required")))
  (define lang (hash-ref opts "--lang" "zh"))
  (unless (hash-has-key? labels lang)
    (raise (usage "usage" "--lang must be zh or en")))
  (define top-n (positive-int-option opts "--top" 10))
  (define file (string->path (car positional)))
  (unless (file-exists? file)
    (raise (failure "file-missing" (format "no such file: ~a" (path->string file)))))
  (define stories
    (with-handlers ([exn:fail? (lambda (e) (raise (failure "stories-unusable" (exn-message e))))])
      (map normalize-story (with-input-from-file file read-json))))
  (define result (hasheq 'ok #t 'command "digest" 'digest (build-digest stories lang top-n)))
  (emit-to out (hash-ref opts "--output" #f) result 'stories (length stories))
  exit-ok)
