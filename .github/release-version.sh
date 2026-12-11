#!/usr/bin/env bash
# Decides what .github/workflows/release.yml releases. Writes tag=<vX.Y.Z or empty> and
# create=<true|false> to $GITHUB_OUTPUT (or prints them when run by hand).
set -euo pipefail
out="${GITHUB_OUTPUT:-/dev/stdout}"
if [[ "${GITHUB_REF:-}" == refs/tags/* ]]; then
  echo "tag=${GITHUB_REF#refs/tags/}" >> "$out"; echo "create=false" >> "$out"; exit 0
fi
ver=$(grep -m1 -E '^## ' CHANGELOG.md | sed -E 's/^## +//; s/[[:space:]]+$//')
if ! [[ "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.]+)?$ ]]; then
  echo "CHANGELOG.md starts with \"$ver\": nothing to release" >&2
  echo "tag=" >> "$out"; echo "create=false" >> "$out"; exit 0
fi
if git rev-parse -q --verify "refs/tags/v$ver" >/dev/null; then
  echo "v$ver is already released" >&2
  echo "tag=" >> "$out"; echo "create=false" >> "$out"; exit 0
fi
echo "Releasing v$ver" >&2
echo "tag=v$ver" >> "$out"; echo "create=true" >> "$out"
