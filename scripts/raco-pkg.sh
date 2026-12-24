#!/usr/bin/env bash
# `raco pkg` for CI.
#
# On Windows, Racket opens HTTPS contexts by walking the system ROOT
# certificate store. GitHub's windows-latest runners carry a certificate that
# OpenSSL cannot decode, and Racket then aborts with
#   X509*->C: argument is not non-null `X509*' pointer
# before any package download starts. Running the package manager with the CA
# bundle shipped by Git for Windows as the only verify source sidesteps the
# store; the other platforms keep `raco pkg` untouched.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) exec racket "$here/raco-pkg-win.rkt" "$@" ;;
  *) exec raco pkg "$@" ;;
esac
