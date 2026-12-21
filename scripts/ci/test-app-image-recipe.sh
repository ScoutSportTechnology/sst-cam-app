#!/usr/bin/env bash
set -euo pipefail

root="$(git rev-parse --show-toplevel)"
tmp="$(mktemp -d)"
trap 'rm -r "$tmp"' EXIT

recipe_command() {
    grep -o 'git ls-files -s .* | sha256sum | cut -d'"'"' '"'"' -f1' "$root/.github/workflows/$1.yml" | head -n 1
}

publish_recipe="$(recipe_command app-image)"
ci_recipe="$(recipe_command ci)"
test -n "$publish_recipe"
test "$publish_recipe" = "$ci_recipe"

mapfile -t triggers < <(sed -n '/^    paths:/,/^  workflow_dispatch:/p' "$root/.github/workflows/app-image.yml" | sed -n "s/^[[:space:]]*- '\(.*\)'$/\1/p")
for path in ${publish_recipe#*git ls-files -s }; do
    [ "$path" = '|' ] && break
    found=false
    for trigger in "${triggers[@]}"; do
        [ "$trigger" = "$path" ] && found=true
    done
    "$found"
done
for source in lib/main.dart assets/icon.png proto/camera.proto android/app/MainActivity.kt; do
    for trigger in "${triggers[@]}"; do
        # Trigger patterns intentionally use shell globs.
        # shellcheck disable=SC2053
        if [[ "$source" == $trigger ]]; then
            echo "Source change triggers image publish: $source" >&2
            exit 1
        fi
    done
done

cd "$tmp"
git init -q
mkdir -p lib assets proto android/app android/gradle/wrapper
echo source > lib/main.dart
echo resource > assets/icon.png
echo contract > proto/camera.proto
echo source > android/app/MainActivity.kt
echo dependency > pubspec.lock
echo dependency > android/settings.gradle.kts
echo dependency > android/app/build.gradle.kts
echo dependency > android/gradle/wrapper/gradle-wrapper.properties
git add lib/main.dart assets/icon.png proto/camera.proto android/app/MainActivity.kt pubspec.lock android/settings.gradle.kts android/app/build.gradle.kts android/gradle/wrapper/gradle-wrapper.properties

hash="$(bash -c "$publish_recipe")"
echo changed > lib/main.dart
echo changed > assets/icon.png
echo changed > proto/camera.proto
echo changed > android/app/MainActivity.kt
git add lib/main.dart assets/icon.png proto/camera.proto android/app/MainActivity.kt
test "$(bash -c "$publish_recipe")" = "$hash"

echo changed > android/app/build.gradle.kts
git add android/app/build.gradle.kts
test "$(bash -c "$publish_recipe")" != "$hash"
