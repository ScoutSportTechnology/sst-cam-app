#!/usr/bin/env bash
set -euo pipefail
url=${PLAYBOOK_INPUT_PR_URL:?}
sha=${PLAYBOOK_INPUT_SHA:?}
base=${PLAYBOOK_INPUT_BASE:?}
[ "$base" = development ] || { echo '{"summary":"Automated squash merge is only allowed into development; main and release require human-controlled merges"}'; exit 1; }
[ "$(gh pr view "$url" --json headRefOid --jq .headRefOid)" = "$sha" ] || { echo '{"summary":"PR head changed; return to checks"}'; exit 1; }
[ "$(gh pr view "$url" --json baseRefName --jq .baseRefName)" = "$base" ] || { echo '{"summary":"PR base changed; return to checks and approval"}'; exit 1; }
# Approval can wait while CI is rerun: fail closed if any current check is not green.
[ "$(gh pr checks "$url" --required --json bucket --jq 'length > 0 and all(.[]; .bucket == "pass" or .bucket == "skipping")')" = true ] || { echo '{"summary":"Required PR checks are not green"}'; exit 1; }
gh pr merge "$url" --squash --match-head-commit "$sha"
printf '{"summary":"PR squash-merged after approval"}\n'
