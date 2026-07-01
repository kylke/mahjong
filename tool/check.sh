#!/usr/bin/env bash
# Run dart analyze + dart test across all packages.
# Usage: ./tool/check.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

for pkg in "$root"/packages/*; do
  if [ -f "$pkg/pubspec.yaml" ]; then
    echo "==> $(basename "$pkg")"
    (cd "$pkg" && dart analyze --fatal-warnings)
    (cd "$pkg" && dart test)
  fi
done

if [ -d "$root/apps" ]; then
  for app in "$root"/apps/*; do
    if [ -f "$app/pubspec.yaml" ]; then
      echo "==> app: $(basename "$app")"
      (cd "$app" && dart analyze --fatal-warnings)
    fi
  done
fi

echo "All checks passed."