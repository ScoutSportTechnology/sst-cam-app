---
type: fix
title: Seed Android build dependencies in the CI image
updated: 2026-12-16
tags: [ci, android, gradle]
resource: [.devcontainer/Dockerfile, .github/workflows/ci.yml, .github/workflows/app-image.yml, .github/workflows/publish.yml]
---

PR #66's compile job failed twice on fresh runners: Gradle tried installing Android CMake 3.22.1 and fetching Kotlin plugin dependencies from the network. A retry passed only after these downloads succeeded. The image now installs CMake and builds the debug-dev and release-stage variants once to populate Gradle's dependency cache and wrapper distribution. It retains only those portable cache directories under `/home/vscode/.gradle-seed`, not the temporary app sources or APKs.

CI and publish bind `.ci-cache/gradle` over `/home/vscode/.gradle`, so the image's normal Gradle home would be hidden. Before a build, `seed-gradle-cache.sh` copies the seed into an *empty* mount and leaves nonempty restored caches alone, with ownership for the `vscode` build user. Missing dependencies may still need the network when the project or Flutter SDK changes. The image recipe hash covers its build inputs, including the proto gitlink and seed script; update `app-image/VERSION` and the compose tag together when changing that recipe, and publish the image before CI checks the new tag. Verify with a fresh empty mount for each variant and inspect build output for SDK installs or Gradle artifact downloads.
