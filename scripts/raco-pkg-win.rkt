#lang racket/base
;; `raco pkg` with the CA bundle shipped by Git for Windows as the only
;; verify source. Invoked by scripts/raco-pkg.sh on Windows runners, where
;; Racket's walk through the system ROOT store dies on a certificate OpenSSL
;; cannot decode. Arguments are the `raco pkg` arguments without "pkg".
(require openssl)

(ssl-default-verify-sources
 (list (build-path "C:/Program Files/Git/mingw64/etc/ssl/certs/ca-bundle.crt")))
(dynamic-require '(submod pkg/main main) #f)
