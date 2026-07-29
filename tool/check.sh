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
# Usage:   ./tool/check.sh
# Exit:    0 if all packages pass, non-zero on first failure.
set -euo pipefail
shopt -s nullglob

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

for pkg in "$root"/packages/*; do
  if [ -f "$pkg/pubspec.yaml" ]; then
    echo "==> $(basename "$pkg")"
    (cd "$pkg" && dart analyze --fatal-warnings)
    (cd "$pkg" && dart test)
  fi
done

if [ -d "$root/apps" ]; then
  if command -v flutter >/dev/null 2>&1; then
    for app in "$root"/apps/*; do
      if [ -f "$app/pubspec.yaml" ]; then
        echo "==> app: $(basename "$app")"
        (cd "$app" && flutter analyze)
        (cd "$app" && flutter test)
      fi
    done
  else
    echo "==> flutter not found; skipping app checks (apps/mahjong_app)"
  fi
fi

echo "All checks passed."