#!/usr/bin/env bash
# Offline contract guard. The real Ed25519 private key must never enter PR CI.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
release="$ROOT/.github/workflows/release.yml"
backend="$ROOT/backend/update.rkt"
update_check="$ROOT/backend/update-check.rkt"
signer="$ROOT/scripts/make-update-manifest.sh"
require() { grep -Fq -- "$1" "$release" || { echo "missing release guard: $1" >&2; exit 1; }; }
require 'Require Ed25519 update signing secret before packaging'
require "if: startsWith(github.ref, 'refs/tags/v')"
# Check both the preflight and publish guards, not just a comment.
test "$(grep -Fc "if: startsWith(github.ref, 'refs/tags/v')" "$release")" -ge 3
require 'Require Apple credentials for tagged releases'
require 'bash scripts/check-release-version.sh "$GITHUB_REF_NAME"'
require 'Sign and require trusted update feed (update-manifest.json)'
require 'scripts/make-update-manifest.sh "$GITHUB_REF_NAME" dist "$KEY_PEM"'
require 'test -s dist/update-manifest.json'
require 'refusing unsigned release'
if grep -Fq 'release ships without an update manifest' "$release"; then
  echo 'unsafe optional update manifest fallback remains' >&2; exit 1
fi
grep -Fq 'https://github.com/turlamai-labs/hackdigest/releases' "$backend"
grep -Fq 'https://github.com/turlamai-labs/hackdigest/releases/download' "$signer"
# update-check.rkt (startup detection) must also name only the canonical
# origin: the legacy-org endpoints 404 and silently disable the banner.
grep -Fq '/repos/turlamai-labs/hackdigest/releases/latest' "$update_check"
# Include shipped desktop source so the user-facing GitHub button cannot
# regress to the renamed owner while backend-only signing tests still pass.
if grep -R -F -q 'turinglambdaai/hackdigest' \
     "$backend" "$update_check" "$signer" "$ROOT/apps/desktop/src"; then
  echo 'legacy owner origin remains in backend or shipped frontend' >&2; exit 1
fi
echo 'release-signing: mandatory Ed25519 feed and canonical update URLs verified'
