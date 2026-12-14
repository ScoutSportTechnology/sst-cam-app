#!/usr/bin/env bash
set -euo pipefail
area=${PLAYBOOK_INPUT_AREA:-all}
base=${PLAYBOOK_INPUT_BASE:-development}
case "$area" in app|proto|docs|all) ;; *) printf '{"summary":"Unknown check area: %s"}\n' "$area"; exit 1 ;; esac
[[ "$base" = development || "$base" = main || "$base" =~ ^release/[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo '{"summary":"Invalid base branch"}'; exit 1; }
fail() { printf '{"summary":"%s"}\n' "$1"; exit 1; }
git fetch -q origin "refs/heads/$base:refs/remotes/origin/$base" || fail "Cannot fetch origin/$base"
paths=$(git diff --name-only "origin/$base...HEAD" --) || fail "Cannot compare with origin/$base"
# Docs checks must not silently skip playbook scripts or other non-doc files.
export BASE="$base" CI=true
if [ "$area" = docs ]; then
  if [ -z "$paths" ] || printf '%s\n' "$paths" | grep -Evq '^(docs/|README\.md$|AGENTS\.md$|LICENSE$|CHANGELOG\.md$)'; then
    fail "Docs area includes non-documentation paths; choose app, proto or all"
  fi
  timeout 3600 just lint || fail "Documentation lint failed or timed out"
  printf '{"summary":"Documentation-only diff; lint passed without build"}\n'
  exit 0
fi
if [ "$area" = app ] || [ "$area" = all ]; then
  timeout 3600 just ci || fail "Full just ci failed or timed out; inspect lint/compile/test output"
fi
if [ "$area" = proto ]; then
  timeout 300 bash scripts/ci/check-proto-pin.sh "$base" || fail "Proto submodule pin check failed or timed out"
  before=$(mktemp -d)
  trap 'rm -rf "$before"' EXIT
  if [ -d lib/models/proto ]; then cp -a lib/models/proto/. "$before/"; fi
  timeout 300 just gen-proto || fail "Proto generation failed or timed out"
  timeout 30 diff -qr "$before" lib/models/proto || fail "Proto generated bindings changed; inspect generated output"
fi
printf '{"summary":"Checks passed for %s"}\n' "$area"
