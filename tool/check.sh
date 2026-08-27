#!/usr/bin/env bash
#
# check.sh — the canonical CI command for this repo.
#
# Runs `dart analyze --fatal-warnings` + `dart test` in every package
# under packages/ (and apps/ if it exists). Fails fast on the first
# error (set -e). This is not a duplicate of `dart test` — `dart test`
# only tests a single package, whereas this script covers all packages
# plus static analysis.
#
# On machines where the Flutter SDK (or $HOME) is on a read-only
# filesystem, the `flutter`/`dart` wrapper scripts fail writing the
# engine stamp before running any Dart code, and flutter_tools cannot
# open its cache lockfile. This script detects that layout and:
#   1. prefers the dart-sdk binary bundled inside the Flutter SDK
#      (bypasses the `bin/dart` wrapper),
#   2. exports FLUTTER_ALREADY_LOCKED=true (skips the lockfile write),
#   3. redirects HOME/TMPDIR to a scratch dir inside the workspace when
#      the real ones are read-only, pinning PUB_CACHE to the real pub
#      cache so package_config paths stay valid,
#   4. invokes flutter_tools.snapshot directly for the app steps.
# Standard installs are unaffected — the logic degrades to plain
# `dart`/`flutter` behavior there. See TODO.md "Priority 5".
#
# Usage:   ./tool/check.sh
# Exit:    0 if all packages pass, non-zero on first failure.
set -euo pipefail
shopt -s nullglob

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Resolve the dart binary. Prefer the dart-sdk bundled inside a Flutter
# SDK install (bypasses the flutter `bin/dart` wrapper, which dies on a
# read-only SDK when writing engine.stamp). Fall back to PATH.
sdk_dart="$(command -v flutter 2>/dev/null | xargs -r dirname)/cache/dart-sdk/bin/dart"
if [ -x "$sdk_dart" ]; then
  DART="$sdk_dart"
else
  DART="$(command -v dart 2>/dev/null || echo dart)"
fi

flutter_root=""
if [ -x "$sdk_dart" ]; then
  flutter_root="$(cd "$(dirname "$sdk_dart")/../../../.." && pwd)"
fi

# Writable scratch HOME/TMP for tool state (telemetry, session files)
# when the real ones are read-only. PUB_CACHE is pinned to the real
# user cache — a redirected HOME would otherwise move the default pub
# cache location and rewrite package_config.json to stale paths.
scratch=""
if ! (touch "$HOME/.check_sh_probe" 2>/dev/null); then
  scratch="$(mktemp -d "$root/.check_sh_home.XXXXXX")"
  trap 'rm -rf "$scratch"' EXIT
  export HOME="$scratch"
  export TMPDIR="$scratch"
  real_home="$(getent passwd "$(id -u)" | cut -d: -f6)"
  [ -d "$real_home/.pub-cache" ] && export PUB_CACHE="$real_home/.pub-cache"
fi
export FLUTTER_ALREADY_LOCKED=true

# CLI subprocess e2e tests spawn `dart` from PATH; with the wrapper first
# on PATH they die on the engine-stamp write. Prepend the real dart-sdk
# bin so those subprocesses get a working `dart`.
if [ -x "$sdk_dart" ]; then
  export PATH="$(dirname "$sdk_dart"):$PATH"
fi

for pkg in "$root"/packages/*; do
  if [ -f "$pkg/pubspec.yaml" ]; then
    echo "==> $(basename "$pkg")"
    (cd "$pkg" && "$DART" analyze --fatal-warnings)
    (cd "$pkg" && "$DART" test)
  fi
done

if [ -d "$root/apps" ]; then
  if [ -n "$flutter_root" ] || command -v flutter >/dev/null 2>&1; then
    for app in "$root"/apps/*; do
      if [ -f "$app/pubspec.yaml" ]; then
        echo "==> app: $(basename "$app")"
        if [ -n "$flutter_root" ]; then
          # Direct snapshot invocation (read-only-safe path). The periodic
          # version check writes flutter_version_check.stamp into the SDK —
          # fatal on a read-only install — so disable it here.
          (cd "$app" && "$DART" \
            --packages="$flutter_root/packages/flutter_tools/.dart_tool/package_config.json" \
            "$flutter_root/bin/cache/flutter_tools.snapshot" --suppress-analytics --no-version-check analyze)
          (cd "$app" && "$DART" \
            --packages="$flutter_root/packages/flutter_tools/.dart_tool/package_config.json" \
            "$flutter_root/bin/cache/flutter_tools.snapshot" --suppress-analytics --no-version-check test)
        else
          (cd "$app" && flutter analyze)
          (cd "$app" && flutter test)
        fi
      fi
    done
  else
    echo "==> flutter not found; skipping app checks (apps/mahjong_app)"
  fi
fi

echo "All checks passed."