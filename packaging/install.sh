#!/bin/sh
# Installs Trævl for this user only, without root, and updates it. `install.sh remove` takes it away again (your data stays).
set -eu
cd "$(dirname "$0")/.."
bin="$HOME/.local/bin" lib="$HOME/.local/lib/traevl" data="${XDG_DATA_HOME:-$HOME/.local/share}"
if [ "${1:-}" = remove ]; then
    rm -rf "$lib"; rm -f "$bin/traevl" "$data/applications/traevl.desktop" "$data/icons/hicolor/scalable/apps/traevl.svg"
    exit
fi
for p in curl unzip; do command -v $p >/dev/null || { echo "$p is missing" >&2; exit 1; }; done
new="$lib.new"; rm -rf "$new"; mkdir -p "$new/ext" "$bin"
for d in actors application.ini bin chrome chrome.manifest defaults localization modules; do cp -R "desktop/$d" "$new/"; done
rm -f "$new"/defaults/preferences/firefox.js*   # read from the installed Firefox at the first start
sed -i "s/^BuildID=.*/BuildID=$(date +%Y%m%d%H%M%S)/" "$new/application.ini"   # the engine forgets what it kept of the version before
if [ -e desktop/ext/ublock-origin.xpi ]; then cp desktop/ext/*.xpi "$new/ext/"
else curl -fsSL -o "$new/ext/ublock-origin.xpi" https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi; fi
rm -rf "$lib"; mv "$new" "$lib"   # whole, so that a running one never sees half of it
ln -sfn "$lib/bin/traevl" "$bin/traevl"
install -Dm644 packaging/traevl.svg "$data/icons/hicolor/scalable/apps/traevl.svg"
"$lib/bin/traevl" --entry
command -v update-desktop-database >/dev/null && update-desktop-database "$data/applications" || true
echo "Installed. Start it from the menu or with $bin/traevl. If it was open, close all its windows first"
