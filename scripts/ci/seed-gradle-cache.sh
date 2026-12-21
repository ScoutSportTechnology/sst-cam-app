#!/usr/bin/env bash
set -euo pipefail

seed="$1"
cache="$2"
mkdir -p "$cache"
if [ -z "$(ls -A "$cache")" ]; then
  cp -a "$seed/caches" "$seed/wrapper" "$seed/init.d" "$cache/"
  chown -R 1000:1000 "$cache"
fi
