# Inspired by: https://blog.devops.dev/developing-flutter-applications-inside-a-devcontainer-4b13de5369e2

# --- Builder Stage ---
FROM --platform=linux/amd64 debian:bookworm-slim AS builder

# Avoid warnings by switching to noninteractive
ARG DEBIAN_FRONTEND=noninteractive

ENV ANDROID_SDK_ROOT=/android-sdk
ENV ANDROID_NDK_VERSION=28.2.13676358
ENV ANDROID_PLATFORM_VERSION=android-36
ENV ANDROID_BUILD_TOOLS_VERSION=34.0.0
ENV FLUTTER_SDK_ROOT=/flutter
ENV FLUTTER_SDK_VERSION=3.41.9-stable

RUN apt-get update \
    && apt-get -y install --no-install-recommends \
    wget \
    unzip \
    xz-utils \
    openjdk-17-jdk \
    && apt-get autoremove -y \
    && apt-get clean -y \
    && rm -rf /var/lib/apt/lists/*

# Download and install Android Command Line Tools
RUN mkdir -p ${ANDROID_SDK_ROOT}/cmdline-tools \
    && wget -O commandlinetools.zip "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip" \
    && unzip commandlinetools.zip -d ${ANDROID_SDK_ROOT}/cmdline-tools \
    && mv ${ANDROID_SDK_ROOT}/cmdline-tools/cmdline-tools ${ANDROID_SDK_ROOT}/cmdline-tools/latest \
    && rm commandlinetools.zip

# Accept Android SDK licenses and install necessary components
RUN yes | ${ANDROID_SDK_ROOT}/cmdline-tools/latest/bin/sdkmanager --licenses && \
    ${ANDROID_SDK_ROOT}/cmdline-tools/latest/bin/sdkmanager "build-tools;${ANDROID_BUILD_TOOLS_VERSION}" "cmake;3.22.1" "ndk;${ANDROID_NDK_VERSION}" "platform-tools" "platforms;android-34" "platforms;android-35" "platforms;${ANDROID_PLATFORM_VERSION}"

# Download and install Flutter
RUN mkdir -p ${FLUTTER_SDK_ROOT} \
    && wget -O flutter.tar.xz "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_SDK_VERSION}.tar.xz" \
    && tar xf flutter.tar.xz -C ${FLUTTER_SDK_ROOT} --strip-components=1 \
    && rm flutter.tar.xz

# --- Final Stage ---
FROM --platform=linux/amd64 debian:bookworm-slim AS final

ARG USER_UID=1000
ARG USER_GID=$USER_UID

ENV ANDROID_SDK_ROOT=/home/vscode/android-sdk
ENV FLUTTER_SDK_ROOT=/home/vscode/flutter
ENV PATH=$PATH:${ANDROID_SDK_ROOT}/cmdline-tools/latest/bin
ENV PATH=$PATH:${ANDROID_SDK_ROOT}/platform-tools
ENV PATH=$PATH:${FLUTTER_SDK_ROOT}/bin
ENV PATH=$PATH:/home/vscode/.pub-cache/bin

RUN dpkg --add-architecture amd64 \
    && apt-get update \
    && apt-get -y install --no-install-recommends \
    curl \
    git \
    unzip \
    xz-utils \
    zip \
    openjdk-17-jdk \
    libglu1-mesa \
    libc6:amd64 \
    socat \
    openssh-client \
    sudo \
    python3 \
    protobuf-compiler \
    shellcheck \
    && apt-get autoremove -y \
    && apt-get clean -y \
    && rm -rf /var/lib/apt/lists/*

# Install Node.js 22.x via NodeSource (baked into image — no per-container download)
# Pinned to setup_22.x rather than setup_lts.x to prevent silent Node.js major-version bumps on rebuild.
RUN curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && apt-get clean -y \
    && rm -rf /var/lib/apt/lists/*

# Create a non-root user
RUN groupadd --gid ${USER_GID} vscode \
    && useradd --uid ${USER_UID} --gid ${USER_GID} -m vscode \
    && echo vscode ALL=\(root\) NOPASSWD:ALL > /etc/sudoers.d/vscode \
    && chmod 0440 /etc/sudoers.d/vscode

USER vscode

# Copy SDKs from the builder stage to the user's home directory
COPY --from=builder --chown=vscode:vscode /android-sdk ${ANDROID_SDK_ROOT}
COPY --from=builder --chown=vscode:vscode /flutter ${FLUTTER_SDK_ROOT}

USER root
RUN curl -fsSL https://github.com/casey/just/releases/download/1.59.0/just-1.59.0-x86_64-unknown-linux-musl.tar.gz \
    | tar xz -C /usr/local/bin just
USER vscode

COPY --chown=vscode:vscode pubspec.yaml pubspec.lock /tmp/app/
RUN cd /tmp/app && flutter pub get && dart pub global activate protoc_plugin 21.1.2
RUN cp -a /home/vscode/.pub-cache /home/vscode/.pub-cache-seed

# Resolve the real debug and release graphs; source/APKs stay out of the image.
COPY --chown=vscode:vscode .devcontainer/gradle-seed.init.gradle /home/vscode/.gradle/init.d/seed.init.gradle
RUN --mount=type=bind,source=.,target=/tmp/app-source,ro \
    export GRADLE_OPTS='-Dorg.gradle.daemon=false -Dorg.gradle.internal.repository.max.retries=6 -Dorg.gradle.internal.repository.initial.backoff=2000 -Dorg.gradle.internal.http.connectionTimeout=60000 -Dorg.gradle.internal.http.socketTimeout=60000' \
    && cp -a /tmp/app-source/android /tmp/app-source/lib /tmp/app-source/assets /tmp/app-source/proto /tmp/app/ \
    && cd /tmp/app \
    && mkdir -p lib/models/proto \
    && protoc --dart_out=lib/models/proto -I proto proto/*.proto \
    && flutter build apk --debug --flavor dev --dart-define=APP_ENV=dev \
    && flutter build apk --release --flavor stage --dart-define=APP_ENV=stage --target-platform android-arm64 \
    && (cd android && ./gradlew --stop) \
    && mkdir -p /home/vscode/.gradle-seed/caches \
    && cp -a /home/vscode/.gradle/caches/modules-2 /home/vscode/.gradle-seed/caches/ \
    && cp -a /home/vscode/.gradle/wrapper /home/vscode/.gradle/init.d /home/vscode/.gradle-seed/ \
    && find /home/vscode/.gradle-seed \( -name '*.lock' -o -name gc.properties \) -delete \
    && rm -rf /tmp/app /home/vscode/.gradle
COPY --chown=vscode:vscode scripts/ci/seed-gradle-cache.sh /home/vscode/.gradle-seed/seed-gradle-cache.sh
RUN chmod +x /home/vscode/.gradle-seed/seed-gradle-cache.sh
