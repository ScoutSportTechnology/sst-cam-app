#!/usr/bin/env bash
set -euo pipefail

root="$(git rev-parse --show-toplevel)"
gradle_bin="$(find "${GRADLE_USER_HOME:-$HOME/.gradle}/wrapper/dists/gradle-8.12-all" -path '*/bin/gradle' -print -quit)"
test -n "$gradle_bin"
tmp="$(mktemp -d)"
trap 'rm -r "$tmp"' EXIT
mkdir -p "$tmp/gradle-home/init.d" "$tmp/build"
cp "$root/.devcontainer/gradle-seed.init.gradle" "$tmp/gradle-home/init.d/seed.init.gradle"
cat > "$tmp/build/settings.gradle" <<'GRADLE'
import org.gradle.api.initialization.resolve.RepositoriesMode

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
}
gradle.settingsEvaluated { settings ->
    def pluginRepositories = settings.pluginManagement.repositories.collect { it.url.toString() }
    assert pluginRepositories.contains('https://maven-central.storage-download.googleapis.com/maven2/')
    assert pluginRepositories.contains('https://plugins.gradle.org/m2')
}
rootProject.name = 'seed-init-test'
GRADLE
cat > "$tmp/build/build.gradle" <<'GRADLE'
tasks.register('checkSeedInit')
GRADLE
GRADLE_USER_HOME="$tmp/gradle-home" \
    "$gradle_bin" \
    -p "$tmp/build" --offline --no-daemon checkSeedInit
