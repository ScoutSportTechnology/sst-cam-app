#!/usr/bin/env bash
set -uo pipefail
# The existing rig harness owns the emulator, Bumble, and one Jetson session; its APP is pinned to an old checkout.
runner=/root/rig/run-hil.sh
power=/root/.config/opencode/skills/jetson-hil/jetson-hil.sh
start=$(date +%s)
rc=1
state=unknown
if [ ! -f "$runner" ]; then
  echo 'Rig harness unavailable' >&2
elif [ ! -x "$power" ]; then
  echo 'Jetson HIL status tool unavailable' >&2
elif timeout 3600 just compile; then
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  export RIG_RUNNER_COPY="$tmp/run-hil.sh" RIG_APP_WORKTREE="$PWD"
  if python3 - "$runner" <<'PY'
import os
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
old = 'APP=/root/wt/p14c/sst-cam-app'
self_call = '"$R/run-hil.sh" --inside'
if source.count(old) != 1 or source.count(self_call) != 1:
    raise SystemExit('Rig harness changed; refuse to run against the wrong checkout')
source = source.replace(old, 'APP=' + os.environ['RIG_APP_WORKTREE'])
source = source.replace(self_call, '"$RIG_RUNNER_COPY" --inside')
Path(os.environ['RIG_RUNNER_COPY']).write_text(source)
PY
  then
    timeout --signal=TERM --kill-after=60s 1500 bash "$RIG_RUNNER_COPY"
    rc=$?
    if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then
      echo 'Rig harness timed out; a human must verify rig and Jetson cleanup' >&2
    fi
  fi
fi
state=$("$power" status) || state=unknown
duration=$(( $(date +%s) - start ))
if [ "$state" != off ]; then
  printf 'Jetson power state is %s after rig session\n' "$state" >&2
  [ "$rc" -ne 0 ] || rc=1
fi
python3 -c 'import json,sys; print(json.dumps({"summary":"App rig integration_test/hil duration " + sys.argv[1] + "s, exit code " + sys.argv[2] + ", Jetson power state " + sys.argv[3]}))' "$duration" "$rc" "$state"
exit "$rc"
