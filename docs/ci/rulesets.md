# GitHub rulesets — sst-cam-app

The development, release-branches, and main rulesets require the `lint`,
`compile`, and `test` jobs in `.github/workflows/ci.yml`. All three jobs report
on PRs to `development`, `release/**`, and `main`. `lint` always runs; `compile`
and `test` skip docs-only PRs and PRs to `main` (a skipped job satisfies the
required check). No release APK is built in a PR; `compile` produces a debug
APK only. Run `just ci` locally before opening a PR.

## App image and build caches

`.github/workflows/app-image.yml` publishes the image pinned by
`app-image/VERSION` and `.devcontainer/docker-compose.yml`. The image installs
Android CMake 3.22.1 and resolves debug-dev and release-stage Gradle dependencies
at build time, retaining the Gradle wrapper, dependency caches, and an init
script that adds a Google-hosted Maven Central mirror to settings-level
repositories in `/home/vscode/.gradle-seed`. It does not add project-level
repositories: Flutter's included build rejects those. The `ci.yml` and
`publish.yml` jobs bind `.ci-cache/gradle` over the build user's Gradle home;
before each build they copy the seed into an empty mount, without overwriting a
restored cache. Their root-run build containers explicitly set
`GRADLE_USER_HOME=/home/vscode/.gradle` so Gradle uses that mount. This is
intended to avoid the known SDK and Kotlin downloads on a fresh runner, but
changed dependencies or Flutter SDK versions can still require network access.

When a Dockerfile or dependency input changes, bump `app-image/VERSION` and the
compose image tag together. The image recipe hash covers the Dockerfile, seed
scripts, pubspec manifests, Android Gradle configuration and `.dockerignore`;
app source, assets and the proto gitlink are excluded because their changes do
not change the dependency cache. CI checks the tag and recipe label before
running build jobs. Publish the new image before depending on its tag in CI.
For a fresh cache check, run both build variants with separate empty Gradle
mounts and inspect logs for SDK component installs and Gradle artifact downloads.

`release.yml` handles pushes to `development` (alpha), `release/**` (beta/rc),
and `main` (promote the last rc without rebuilding). A release-branch dispatch
with `to: rc` promotes the latest beta after hardware sign-off. It calls
`publish.yml` to build and publish prereleases. Stable promotion copies only
the production APK, with SHA-256 verification. Only workflows mint tags.

`development` and `release/**` accept changes through PRs. `main` requires
Raul's approval before merge and never builds a release APK. The Release Tags
ruleset protects `v*` tags from update or deletion. Do not change rulesets as
part of an app PR.

To inspect check names and existing rulesets without changing settings:

```bash
gh api repos/:owner/:repo/commits/<head-sha>/check-runs --jq '.check_runs[].name'
gh api repos/:owner/:repo/rulesets --jq '.[] | {id,name,enforcement}'
```
