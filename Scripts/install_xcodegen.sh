#!/bin/bash
# Installiert eine feste, per Prüfsumme gesicherte XcodeGen-Version.
set -euo pipefail
VERSION=2.49.1
SHA=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
DIR="${RUNNER_TEMP:-/tmp}/xcodegen-$VERSION"
mkdir -p "$DIR"
curl -fsSL --retry 3 -o "$DIR/x.zip" "https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip"
echo "$SHA  $DIR/x.zip" | shasum -a 256 -c -
unzip -qo "$DIR/x.zip" -d "$DIR"
if [ -n "${GITHUB_PATH:-}" ]; then echo "$DIR/xcodegen/bin" >> "$GITHUB_PATH"; else echo "$DIR/xcodegen/bin"; fi
