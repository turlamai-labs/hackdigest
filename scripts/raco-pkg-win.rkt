#lang racket/base
;; `raco pkg` with a single PEM CA bundle as the only verify source.
;; Invoked by scripts/raco-pkg.sh on Windows runners, where Racket's walk
;; through the system ROOT store dies on a certificate OpenSSL cannot decode.
;; RACKET_CA_BUNDLE must name the bundle; arguments are the `raco pkg`
;; arguments without "pkg".
(require openssl)

(define bundle (getenv "RACKET_CA_BUNDLE"))
(unless (and bundle (file-exists? bundle))
  (error 'raco-pkg-win "RACKET_CA_BUNDLE must name an existing CA bundle; got ~e" bundle))
(printf "raco-pkg: verify source ~a\n" bundle)
(ssl-default-verify-sources (list bundle))
(dynamic-require '(submod pkg/main main) #f)
