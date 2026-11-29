#!/bin/bash
# Checks that every surface matches the Featured block in docs/features.md:
# scripts/check-featured.sh. Runs FeaturedTests (block vs Featured.swift) and
# FeaturedSurfacesTests (README, docs/index.html, welcome). Read-only.
# Used by scripts/release-preflight.sh; exits 1 and names the surface on drift.
set -uo pipefail
cd "$(dirname "$0")/.."
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
if scripts/test.sh --filter 'FeaturedTests|FeaturedSurfacesTests' > "$LOG" 2>&1; then
  echo "featured surfaces match docs/features.md"
  exit 0
fi
echo "featured surfaces drift from docs/features.md. Failing checks:"
grep -E "recorded an issue|✘|error:" "$LOG" | sed 's/^/      /' | head -15
FAILS="$(grep -E "^.*✘ Test [a-zA-Z]+\(\) recorded" "$LOG" | sed -E 's/.*✘ Test ([a-zA-Z]+)\(\).*/\1/' | sed -E 's/^(readme|site|welcome|turnSummary).*/\1/' | sort -u | tr '\n' ' ')"
echo "      surfaces: ${FAILS:-see scripts/test.sh --filter FeaturedSurfacesTests}"
exit 1
