---
type: fix
title: Seed Android build dependencies in the CI image
updated: 2026-12-17
tags: [ci, android, gradle]
resource: [.devcontainer/Dockerfile, app-image/VERSION, scripts/ci/seed-gradle-cache.sh, .github/workflows/ci.yml, .github/workflows/app-image.yml, .github/workflows/publish.yml]
---

PR #66's compile job failed twice on fresh runners: Gradle tried installing Android CMake 3.22.1 and fetching Kotlin plugin dependencies from the network. A retry passed only after these downloads succeeded. The image now installs CMake and builds the debug-dev and release-stage variants once to populate Gradle's dependency cache and wrapper distribution. It retains only those portable cache directories under `/home/vscode/.gradle-seed`, not the temporary app sources or APKs.

CI and publish bind `.ci-cache/gradle` over `/home/vscode/.gradle`, so the image's normal Gradle home would be hidden. Before a build, `seed-gradle-cache.sh` copies the seed into an *empty* mount and leaves nonempty restored caches alone, with ownership for the `vscode` build user. Every CI and publish build container also sets `GRADLE_USER_HOME=/home/vscode/.gradle`: the jobs run as root, whose default Gradle home would otherwise bypass the seeded mount. Missing dependencies may still need the network when the project or Flutter SDK changes. The image recipe hash covers its build inputs, including the proto gitlink and seed script; update `app-image/VERSION` and the compose tag together when changing that recipe, and publish the image before CI checks the new tag. Verify with a fresh empty mount for each variant and inspect build output for SDK installs or Gradle artifact downloads.

The image seed uses a Google-hosted Maven Central mirror and longer Gradle HTTP retries/timeouts after a Maven Central 429 during image construction. It stops Gradle daemons before copying and deleting the temporary Gradle home; otherwise cleanup can race a daemon writing `modules-2`. The init script is copied into empty CI caches alongside the dependencies so the same repository resolves them there. The cache-preservation script has a targeted test at `scripts/ci/test-seed-gradle-cache.sh`. This change does not establish a network-free build until the v2 image is published and both build variants have been exercised from separate empty mounts. See the [PR #66 failure](https://github.com/ScoutSportTechnology/sst-cam-app/actions/runs/49897089945) and [playbook run evidence](/root/scratch/evidence/run_7db19d/brief.md).
