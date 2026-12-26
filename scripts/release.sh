#!/bin/bash
# Usage: scripts/release.sh 0.1.0
# Makes build/notchswarm-<version>.tar.gz from the tag v<version> and prints its sha256 for the formula.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=${1:?version, e.g. 0.1.0}
git rev-parse "v$VERSION" >/dev/null 2>&1 || { echo "tag v$VERSION missing: git tag v$VERSION first"; exit 1; }
mkdir -p build
OUT="build/notchswarm-$VERSION.tar.gz"
git archive --format=tar.gz --prefix="notchswarm-$VERSION/" -o "$OUT" "v$VERSION"
echo "$OUT"
echo "sha256 $(shasum -a 256 "$OUT" | cut -d' ' -f1)"
