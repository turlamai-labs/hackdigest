#!/usr/bin/env bash
# `raco pkg` for CI.
#
# On Windows, Racket opens HTTPS contexts by walking the system ROOT
# certificate store. GitHub's windows-latest runners carry a certificate that
# OpenSSL cannot decode, and Racket then aborts with
#   X509*->C: argument is not non-null `X509*' pointer
# before any package download starts. Running the package manager with the CA
# bundle Git for Windows uses (http.sslCAInfo) as the only verify source
# sidesteps the store; the other platforms keep `raco pkg` untouched.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    bundle="$(git config --system --get http.sslCAInfo || true)"
    if [ -z "$bundle" ] || [ ! -f "$bundle" ]; then
      for candidate in \
        "$(git --exec-path)/../etc/ssl/certs/ca-bundle.crt" \
        "$(git --exec-path)/../ssl/certs/ca-bundle.crt" \
        "/c/Program Files/Git/mingw64/etc/ssl/certs/ca-bundle.crt" \
        "/c/Program Files/Git/mingw64/ssl/certs/ca-bundle.crt"; do
        if [ -f "$candidate" ]; then bundle="$candidate"; break; fi
      done
    fi
    if [ -z "$bundle" ] || [ ! -f "$bundle" ]; then
      echo "raco-pkg.sh: no CA bundle found for Git for Windows" >&2
      exit 1
    fi
    RACKET_CA_BUNDLE="$(cygpath -m "$bundle")" exec racket "$here/raco-pkg-win.rkt" "$@"
    ;;
  *) exec raco pkg "$@" ;;
esac
