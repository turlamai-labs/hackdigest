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
    # The runner's bash may resolve `git` to an MSYS2 toolchain that ships no
    # bundle, so look under the bash installation (Git for Windows) and the
    # known toolchain layouts rather than trusting PATH.
    bash_root="$(cygpath -m "$(dirname "$(dirname "$BASH")")")"
    bundle=""
    for candidate in \
      "$(git config --system --get http.sslCAInfo || true)" \
      "$(git config --global --get http.sslCAInfo || true)" \
      "$bash_root/mingw64/etc/ssl/certs/ca-bundle.crt" \
      "$bash_root/mingw64/ssl/certs/ca-bundle.crt" \
      "$bash_root/usr/ssl/certs/ca-bundle.crt" \
      "C:/Program Files/Git/mingw64/etc/ssl/certs/ca-bundle.crt" \
      "C:/Program Files/Git/mingw64/ssl/certs/ca-bundle.crt" \
      "/ucrt64/etc/ssl/certs/ca-bundle.crt" \
      "/ucrt64/ssl/certs/ca-bundle.crt" \
      "/mingw64/etc/ssl/certs/ca-bundle.crt" \
      "/usr/ssl/certs/ca-bundle.crt"; do
      if [ -n "$candidate" ] && [ -f "$candidate" ]; then bundle="$candidate"; break; fi
    done
    if [ -z "$bundle" ]; then
      # Last resort: fetch the curl CA bundle with PowerShell (.NET validates
      # through SChannel, which does not choke on the runner's store).
      bundle="$RUNNER_TEMP/cacert.pem"
      pwsh -NoProfile -Command "Invoke-WebRequest -Uri 'https://curl.se/ca/cacert.pem' -OutFile '$(cygpath -w "$bundle")'" \
        || { echo "raco-pkg.sh: no CA bundle found (bash at $bash_root)" >&2; exit 1; }
    fi
    RACKET_CA_BUNDLE="$(cygpath -m "$bundle")" exec racket "$here/raco-pkg-win.rkt" "$@"
    ;;
  *) exec raco pkg "$@" ;;
esac
