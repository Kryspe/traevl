#!/bin/sh
# Puts the real uBlock Origin into the app. The sum makes sure that it is the file that was looked at.
set -eu
version=1.78.2 sum=8e2ab7a53250b3543318fe5bf98c5017333296b5d24d6070add67142818d10fe
cd "$(dirname "$0")"
to=app/src/main/assets/extensions/ublock
[ "$(cat "$to/.version" 2>/dev/null || true)" = "$version" ] && exit
file=$(mktemp)
trap 'rm -f "$file"' EXIT
curl -fsSL -o "$file" "https://github.com/gorhill/uBlock/releases/download/$version/uBlock0_$version.firefox.signed.xpi"
echo "$sum  $file" | sha256sum -c -
rm -rf "$to"
mkdir -p "$to"
unzip -q "$file" -d "$to"
rm -rf "$to/META-INF"
echo "$version" > "$to/.version"
