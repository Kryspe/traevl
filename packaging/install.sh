#!/bin/sh
# Installs the browser for this user only, without root. `install.sh remove` takes it away again (settings stay).
set -eu
cd "$(dirname "$0")/.."
bin="$HOME/.local/bin" data="${XDG_DATA_HOME:-$HOME/.local/share}"
if [ "${1:-}" = remove ]; then
    rm -f "$bin/browser" "$data/applications/browser.desktop" "$data/icons/hicolor/scalable/apps/browser.svg"
    exit
fi
cargo build --release --locked
install -Dm755 target/release/browser "$bin/browser"
install -Dm644 packaging/browser.svg "$data/icons/hicolor/scalable/apps/browser.svg"
# desktops start programs without ~/.local/bin in PATH
install -d "$data/applications"
sed "s|^Exec=browser|Exec=$bin/browser|" packaging/browser.desktop > "$data/applications/browser.desktop"
command -v update-desktop-database >/dev/null && update-desktop-database "$data/applications" || true
echo "Installed. Start it from the menu or with $bin/browser"
