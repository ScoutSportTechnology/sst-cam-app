#!/usr/bin/env bash
set -euo pipefail
area=${PLAYBOOK_INPUT_AREA:-all}
base=${PLAYBOOK_INPUT_BASE:-development}
case "$area" in app|proto|docs|all) ;; *) printf '{"summary":"Unknown check area: %s"}\n' "$area"; exit 1 ;; esac
[[ "$base" = development || "$base" = main || "$base" =~ ^release/[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo '{"summary":"Invalid base branch"}'; exit 1; }
fail() { printf '{"summary":"%s"}\n' "$1"; exit 1; }
git fetch -q origin "$base" || fail "Cannot fetch origin/$base"
paths=$(git diff --name-only "origin/$base...HEAD" --) || fail "Cannot compare with origin/$base"
# Mirror the CI paths-filter: only a docs-only change may skip code checks.
code_paths='^(lib|test|integration_test|android|ios|proto|scripts|\.devcontainer|app-image|\.github/workflows)/|^(pubspec\.yaml|pubspec\.lock|analysis_options\.yaml|flutter_launcher_icons-[^/]*\.yaml|justfile)$'
export BASE="origin/$base" CI=true
if [ "$area" = docs ]; then
  if printf '%s\n' "$paths" | grep -Eq "$code_paths"; then
    fail "Docs area includes CI-triggering paths; choose app, proto or all"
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
  timeout 300 just gen-proto || fail "Proto generation failed or timed out"
  timeout 30 git diff --exit-code -- proto lib/models/proto || fail "Proto generation changed tracked files"
fi
printf '{"summary":"Checks passed for %s"}\n' "$area"
