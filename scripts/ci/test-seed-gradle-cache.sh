#!/usr/bin/env bash
set -euo pipefail

root="$(git rev-parse --show-toplevel)"
tmp="$(mktemp -d)"
trap 'rm -r "$tmp"' EXIT
mkdir -p "$tmp/seed/caches/modules-2" "$tmp/seed/wrapper" "$tmp/seed/init.d" "$tmp/cache"
printf 'gradle' > "$tmp/seed/wrapper/distribution"
printf 'artifact' > "$tmp/seed/caches/modules-2/kotlin-stdlib.jar"
printf 'mirror' > "$tmp/seed/init.d/seed.init.gradle"

bash "$root/scripts/ci/seed-gradle-cache.sh" "$tmp/seed" "$tmp/cache"
test "$(cat "$tmp/cache/caches/modules-2/kotlin-stdlib.jar")" = artifact
test "$(cat "$tmp/cache/wrapper/distribution")" = gradle
test "$(cat "$tmp/cache/init.d/seed.init.gradle")" = mirror

printf 'restored' > "$tmp/cache/restored"
printf 'changed' > "$tmp/seed/caches/modules-2/kotlin-stdlib.jar"
bash "$root/scripts/ci/seed-gradle-cache.sh" "$tmp/seed" "$tmp/cache"
test "$(cat "$tmp/cache/caches/modules-2/kotlin-stdlib.jar")" = artifact
test "$(cat "$tmp/cache/restored")" = restored
