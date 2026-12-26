#lang racket/base

;; The agent operation table: every use case reachable without the web
;; UI, with its command, inputs, output JSON and permission. The CLI
;; dispatches on it and docs/AGENT-OPERATIONS.md is rendered from it
;; (`racket backend/operations.rkt > docs/AGENT-OPERATIONS.md`, CI fails
;; on drift). backend/tests/cli-test.rkt pins the contract.

(require racket/format
         racket/string)

(provide agent-operations
         operations->markdown
         CLI-COMMANDS
         exit-ok exit-failure exit-usage)

(define exit-ok 0)
(define exit-failure 1)
(define exit-usage 2)

;; permission: 'network reads Hacker News; 'read touches only files the
;; user names; 'file-write writes exactly the file the user asked for.
(define (agent-operations)
  (list
   (hasheq 'name "fetch-stories"
           'command "fetch"
           'permission 'network
           'inputs "[--feed top|new|best|ask|show|job] [--limit N] [--output <stories.json>]"
           'output "{ok, command, feed, stories: [{id, title, url, score, comments, domain, time, by}], path?}"
           'exit "0 · 1 Hacker News unreachable or a feed item unusable · 2 usage")
   (hasheq 'name "offline-digest"
           'command "digest"
           'permission 'read
           'inputs "<stories.json> [--lang zh|en] [--top N] [--output <digest.json>]"
           'output "{ok, command, digest: {schema, lang, labels, stories, totalScore, totalComments, top, domains}}"
           'exit "0 · 1 file missing or not a story list · 2 usage")
   (hasheq 'name "operation-table"
           'command "operations"
           'permission 'read
           'inputs "none"
           'output "the table itself as JSON"
           'exit "0")))

(define CLI-COMMANDS
  (map (lambda (op) (hash-ref op 'command)) (agent-operations)))

(define (operations->markdown)
  (define rows
    (for/list ([op (in-list (agent-operations))])
      (format "| `~a` | `~a` | ~a | ~a | ~a | ~a |"
              (hash-ref op 'name)
              (hash-ref op 'command)
              (hash-ref op 'permission)
              (hash-ref op 'inputs)
              (hash-ref op 'output)
              (hash-ref op 'exit))))
  (string-append
   "# HackDigest agent operations\n\n"
   "Generated from `backend/operations.rkt` — edit the table, not this file.\n\n"
   "Entry: `racket cli/main.rkt <command>`. One-shot only: no MCP server, no local API. "
   "Every command prints one JSON object; `ok` is the first field to check. "
   "Exit codes: 0 success · 1 failure · 2 usage error. "
   "`digest` is the deterministic, offline front-page digest (counts, top stories, domains, labels in the requested language); "
   "the model-written thread / TL;DR / daily digests need an API key and stay in the app.\n\n"
   "| Use case | Command | Permission | Inputs | Output | Exit codes |\n"
   "|---|---|---|---|---|---|\n"
   (string-join rows "\n")
   "\n"))

(module+ main
  (display (operations->markdown)))
