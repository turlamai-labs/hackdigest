#!/usr/bin/env bash
# `raco pkg` for CI.
#
# On Windows, Racket opens HTTPS contexts by walking the system ROOT
# certificate store. GitHub's windows-latest runners carry a certificate that
# OpenSSL cannot decode, and Racket then aborts with
#   X509*->C: argument is not non-null `X509*' pointer
# before any package download starts. Running the package manager with a PEM
# CA bundle as the only verify source sidesteps the store; the other
# platforms keep `raco pkg` untouched.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    bundle=""
    git_root="$(dirname "$(dirname "$(command -v git)")")"
    for candidate in \
      "$(git config --system --get http.sslCAInfo || true)" \
      "$(git config --global --get http.sslCAInfo || true)" \
      "$git_root/mingw64/etc/ssl/certs/ca-bundle.crt" \
      "$git_root/mingw64/ssl/certs/ca-bundle.crt" \
      "$git_root/usr/ssl/certs/ca-bundle.crt" \
      "/c/Program Files/Git/mingw64/etc/ssl/certs/ca-bundle.crt" \
      "/c/Program Files/Git/mingw64/ssl/certs/ca-bundle.crt" \
      "/c/Windows/System32/curl-ca-bundle.crt"; do
      if [ -n "$candidate" ] && [ -f "$candidate" ]; then bundle="$candidate"; break; fi
    done
    if [ -z "$bundle" ]; then
      echo "raco-pkg.sh: no CA bundle found (git at $git_root)" >&2
      ls "$git_root/mingw64/etc/ssl/certs" "$git_root/mingw64/ssl/certs" "$git_root/usr/ssl/certs" /c/Windows/System32/curl-ca-bundle.crt 2>&1 | sed 's/^/  /' >&2 || true
      exit 1
    fi
    RACKET_CA_BUNDLE="$(cygpath -m "$bundle")" exec racket "$here/raco-pkg-win.rkt" "$@"
    ;;
  *) exec raco pkg "$@" ;;
esac
