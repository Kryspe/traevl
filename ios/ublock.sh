#!/bin/sh
# Puts the real uBlock Origin Lite into the app. The sum makes sure that it is the file that was looked at.
set -eu
version=2026.1223.54 sum=53a276b05d2e1201ba235427c2ebbf4a0b55f6c15e63b390407fe751a00a075f
cd "$(dirname "$0")"
to=Generated/ublock
[ "$(cat Generated/ublock.version 2>/dev/null || true)" = "$version" ] && exit
file=$(mktemp)
trap 'rm -f "$file"' EXIT
curl -fsSL -o "$file" "https://github.com/uBlockOrigin/uBOL-home/releases/download/$version/uBOLite_$version.safari.zip"
echo "$sum  $file" | shasum -a 256 -c -
rm -rf "$to"
mkdir -p "$to"
unzip -q "$file" -d "$to"
echo "$version" > Generated/ublock.version
